import { readFile, readdir } from "node:fs/promises";
import path from "node:path";
import type { BundledApp } from "../src/features/simulator/runtime/protocol.ts";
import {
  DAP_MANIFEST_NAME,
  DAP_SOURCE_DIR,
  DAP_SOURCE_ENTRY_NAME,
  dapCapabilities,
  dapIconPath,
  dapLocalizedName,
  dapPayloadPath,
  dapSourceManifestError,
  isSafeDapPath,
} from "../src/features/simulator/runtime/dap-format.ts";

export interface AppSourceRecord {
  id: string;
  name: string;
  main: string;
  version: string;
  capabilities: string[];
  files: Record<string, string>;
}

export interface ScannedApps {
  publicApps: BundledApp[];
  sources: Record<string, AppSourceRecord>;
}

const ICON_MIME_TYPES: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
};
const MAX_ARCHIVE_PATH_BYTES = 63;
const utf8Decoder = new TextDecoder("utf-8", { fatal: true });

interface SourceFile {
  sourcePath: string;
  archivePath: string;
  data: Uint8Array;
  text: string | null;
}

async function readJsonObject(
  filePath: string,
): Promise<{ value: Record<string, unknown> | null; error: string | null }> {
  try {
    const parsed: unknown = JSON.parse(await readFile(filePath, "utf8"));
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      return { value: parsed as Record<string, unknown>, error: null };
    }
    return {
      value: null,
      error: `${path.basename(filePath)} must contain a JSON object`,
    };
  } catch (error) {
    return {
      value: null,
      error: error instanceof Error ? error.message : String(error),
    };
  }
}

function archivePathFor(sourcePath: string): string | null {
  if (!isSafeDapPath(sourcePath)) {
    return null;
  }
  if ([...sourcePath].some((character) => character.charCodeAt(0) > 0x7f)) {
    return null;
  }
  const archivePath = dapPayloadPath(sourcePath);
  if (
    !isSafeDapPath(archivePath) ||
    Buffer.byteLength(archivePath, "utf8") > MAX_ARCHIVE_PATH_BYTES
  ) {
    return null;
  }
  return archivePath;
}

function resolveAppFile(appDir: string, relativePath: string): string | null {
  if (!isSafeDapPath(relativePath)) {
    return null;
  }
  const root = path.resolve(appDir);
  const resolved = path.resolve(root, relativePath);
  return resolved.startsWith(`${root}${path.sep}`) ? resolved : null;
}

function decodeText(data: Uint8Array): string | null {
  try {
    return utf8Decoder.decode(data);
  } catch {
    return null;
  }
}

async function collectSourceFiles(appDir: string): Promise<SourceFile[]> {
  const srcDir = path.join(appDir, DAP_SOURCE_DIR);
  const files: SourceFile[] = [];
  async function walk(currentDir: string, relativeParts: string[]): Promise<void> {
    const entries = await readdir(currentDir, { withFileTypes: true });
    entries.sort((left, right) => left.name.localeCompare(right.name));
    for (const entry of entries) {
      if (entry.name.startsWith(".")) {
        continue;
      }
      const entryPath = path.join(currentDir, entry.name);
      const parts = [...relativeParts, entry.name];
      if (entry.isDirectory()) {
        await walk(entryPath, parts);
      } else if (entry.isFile()) {
        const sourcePath = [DAP_SOURCE_DIR, ...parts].join("/");
        const archivePath = archivePathFor(sourcePath);
        if (!archivePath) {
          continue;
        }
        const data = await readFile(entryPath);
        files.push({
          sourcePath,
          archivePath,
          data,
          text: decodeText(data),
        });
      }
    }
  }

  await walk(srcDir, []);
  files.sort((left, right) => left.archivePath.localeCompare(right.archivePath));
  return files;
}

function isImage(data: Uint8Array): boolean {
  const png =
    data.length >= 8 &&
    data[0] === 0x89 &&
    data[1] === 0x50 &&
    data[2] === 0x4e &&
    data[3] === 0x47 &&
    data[4] === 0x0d &&
    data[5] === 0x0a &&
    data[6] === 0x1a &&
    data[7] === 0x0a;
  const jpeg =
    data.length >= 3 &&
    data[0] === 0xff &&
    data[1] === 0xd8 &&
    data[2] === 0xff;
  return png || jpeg;
}

export async function scanApps(appsDir: string): Promise<ScannedApps> {
  const publicApps: BundledApp[] = [];
  const sources: Record<string, AppSourceRecord> = {};
  let directories;
  try {
    directories = await readdir(appsDir, { withFileTypes: true });
  } catch {
    return { publicApps, sources };
  }

  directories.sort((left, right) =>
    left.name.localeCompare(right.name, undefined, { sensitivity: "base" }),
  );

  for (const directory of directories) {
    if (
      !directory.isDirectory() ||
      directory.name.startsWith(".") ||
      Buffer.byteLength(directory.name, "utf8") > 32
    ) {
      continue;
    }
    const appDir = path.join(appsDir, directory.name);
    let main: string;
    try {
      main = await readFile(path.join(appDir, DAP_SOURCE_ENTRY_NAME), "utf8");
    } catch {
      continue;
    }

    const manifestResult = await readJsonObject(
      path.join(appDir, DAP_MANIFEST_NAME),
    );
    const manifest = manifestResult.value ?? {};
    const manifestError =
      manifestResult.error ?? dapSourceManifestError(manifest);

    let iconDataUrl: string | null = null;
    const icon = dapIconPath(manifest);
    const iconPath = resolveAppFile(appDir, icon);
    if (iconPath) {
      try {
        const data = await readFile(iconPath);
        if (isImage(data)) {
          const mime =
            ICON_MIME_TYPES[path.extname(iconPath).toLowerCase()] ??
            "application/octet-stream";
          iconDataUrl = `data:${mime};base64,${data.toString("base64")}`;
        }
      } catch {
        iconDataUrl = null;
      }
    }

    const appId =
      typeof manifest.appId === "string" && manifest.appId
        ? manifest.appId
        : directory.name;
    const name = dapLocalizedName(manifest.name, appId);
    const version =
      typeof manifest.version === "string" && manifest.version
        ? manifest.version
        : "1.0.0";
    const capabilities = dapCapabilities(manifest.capabilities) ?? [];

    let files: Record<string, string> = {};
    try {
      const sourceFiles = await collectSourceFiles(appDir);
      files = Object.fromEntries(
        sourceFiles
          .filter((file) => file.text !== null)
          .map((file) => [
            file.archivePath.slice("payload/".length),
            file.text as string,
          ]),
      );
    } catch {
      files = {};
    }

    publicApps.push({
      id: appId,
      key: appId,
      sourceDirectory: directory.name,
      origin: "source",
      name,
      author: "",
      description: "",
      hasIcon: iconDataUrl !== null,
      iconDataUrl,
      manifestError,
      version,
    });
    sources[appId] = {
      id: appId,
      name,
      main,
      version,
      capabilities,
      files,
    };
  }

  return { publicApps, sources };
}
