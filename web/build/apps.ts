import { readFile, readdir } from "node:fs/promises";
import path from "node:path";
import type { BundledApp } from "../src/features/simulator/runtime/protocol.ts";
import {
  DAP_APP_ID_PATTERN,
  DAP_ICON_NAME,
  DAP_ENTRY_NAME,
  DAP_I18N_NAME,
  DAP_LOCALES,
  DAP_MAX_APP_ID_BYTES,
  DAP_MAX_CAPABILITIES,
  DAP_MAX_CAPABILITY_BYTES,
  DAP_MAX_METADATA_BYTES,
  DAP_MAX_NAME_BYTES,
  DAP_MAX_VERSION_BYTES,
  dapIconPath,
  dapLocalizedName,
  dapManifestError,
  dapUtf8Length,
  isSafeDapPath,
} from "../src/features/simulator/runtime/dap-format.ts";
import {
  createZip,
  type ZipEntry,
} from "../src/features/simulator/runtime/zip.ts";

export interface AppSourceRecord {
  id: string;
  name: string;
  main: string;
  version: string;
  capabilities: string[];
}

export interface ScannedApps {
  publicApps: BundledApp[];
  sources: Record<string, AppSourceRecord>;
}

const ICON_MIME_TYPES: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
};
const encoder = new TextEncoder();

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
      main = await readFile(path.join(appDir, DAP_ENTRY_NAME), "utf8");
    } catch {
      continue;
    }

    const manifestResult = await readJsonObject(
      path.join(appDir, "manifest.json"),
    );
    const manifest = manifestResult.value ?? {};
    const i18nResult = await readJsonObject(path.join(appDir, DAP_I18N_NAME));
    const manifestError =
      manifestResult.error ??
      dapManifestError(manifest) ??
      i18nResult.error;

    let iconDataUrl: string | null = null;
    const icon = dapIconPath(manifest);
    if (isSafeDapPath(icon)) {
      const iconPath = path.resolve(appDir, icon);
      const appRoot = path.resolve(appDir);
      if (
        iconPath !== appRoot &&
        iconPath.startsWith(`${appRoot}${path.sep}`)
      ) {
        try {
          const data = await readFile(iconPath);
          const mime =
            ICON_MIME_TYPES[path.extname(iconPath).toLowerCase()] ??
            "application/octet-stream";
          iconDataUrl = `data:${mime};base64,${data.toString("base64")}`;
        } catch {
          iconDataUrl = null;
        }
      }
    }

    const manifestAppId = typeof manifest.appId === "string"
      && DAP_APP_ID_PATTERN.test(manifest.appId)
      && dapUtf8Length(manifest.appId) <= DAP_MAX_APP_ID_BYTES
      ? manifest.appId
      : directory.name;
    const id = manifestAppId;
    const name = dapLocalizedName(i18nResult.value, id);
    const version =
      typeof manifest.version === "string" && manifest.version
        ? manifest.version
        : "1.0.0";
    const capabilities = Array.isArray(manifest.capabilities)
      ? manifest.capabilities.filter(
          (capability): capability is string =>
            typeof capability === "string" && capability.length > 0,
        )
      : [];
    publicApps.push({
      id,
      key: id,
      sourceDirectory: directory.name,
      origin: "source",
      name,
      author: "",
      description: "",
      hasIcon: iconDataUrl !== null,
      iconDataUrl,
      manifestError,
    });
    sources[id] = { id, name, main, version, capabilities };
  }

  return { publicApps, sources };
}

function encodeJson(value: unknown): Uint8Array {
  return encoder.encode(JSON.stringify(value));
}

async function collectExtraPayloadFiles(
  appDir: string,
  reserved: Set<string>,
): Promise<ZipEntry[]> {
  const files: ZipEntry[] = [];
  async function walk(currentDir: string, relativeParts: string[]) {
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
        const name = parts.join("/");
        if (!reserved.has(name)) {
          files.push({ name, data: await readFile(entryPath) });
        }
      }
    }
  }
  await walk(path.join(appDir, "payload"), ["payload"]);
  return files;
}

export async function buildDapArchive(
  appsDir: string,
  appDirName: string,
): Promise<Uint8Array | null> {
  if (!isSafeDapPath(appDirName) || appDirName.includes("/")) {
    return null;
  }
  const appDir = path.join(appsDir, appDirName);
  const manifestResult = await readJsonObject(
    path.join(appDir, "manifest.json"),
  );
  const i18nResult = await readJsonObject(path.join(appDir, DAP_I18N_NAME));
  const manifest = manifestResult.value;
  const i18n = i18nResult.value;
  if (!manifest || !i18n || dapManifestError(manifest)) {
    return null;
  }

  const appId = manifest.appId;
  const version = manifest.version;
  if (
    typeof appId !== "string" ||
    !DAP_APP_ID_PATTERN.test(appId) ||
    dapUtf8Length(appId) > DAP_MAX_APP_ID_BYTES ||
    typeof version !== "string" ||
    !version ||
    dapUtf8Length(version) > DAP_MAX_VERSION_BYTES
  ) {
    return null;
  }
  const localized: Record<string, string> = {};
  for (const locale of DAP_LOCALES) {
    const value = i18n[locale];
    if (typeof value !== "string" || !value) {
      return null;
    }
    if (dapUtf8Length(value) > DAP_MAX_NAME_BYTES) {
      return null;
    }
    localized[locale] = value;
  }
  const rawCapabilities = manifest.capabilities;
  if (rawCapabilities !== undefined && !Array.isArray(rawCapabilities)) {
    return null;
  }
  if ((rawCapabilities ?? []).length > DAP_MAX_CAPABILITIES) {
    return null;
  }
  const capabilities: string[] = [];
  for (const value of rawCapabilities ?? []) {
    if (
      typeof value !== "string" ||
      !value ||
      dapUtf8Length(value) > DAP_MAX_CAPABILITY_BYTES
    ) {
      return null;
    }
    capabilities.push(value);
  }

  let main: Uint8Array;
  let icon: Uint8Array;
  try {
    [main, icon] = await Promise.all([
      readFile(path.join(appDir, DAP_ENTRY_NAME)),
      readFile(path.join(appDir, DAP_ICON_NAME)),
    ]);
  } catch {
    return null;
  }
  if (main.length === 0) {
    return null;
  }

  const outputManifest = {
    formatVersion: 1,
    appId,
    version,
    device: [
      {
        series: "read",
        model: "read_0",
        edition: 1,
        icon: "payload/icons/read_0.png",
      },
    ],
    capabilities,
  };
  const entries: ZipEntry[] = [
    { name: "manifest.json", data: encodeJson(outputManifest) },
    { name: "payload/i18n.json", data: encodeJson(localized) },
    { name: "payload/icons/read_0.png", data: icon },
    { name: "payload/main.lua", data: main },
  ];
  entries.push(
    ...(await collectExtraPayloadFiles(
      appDir,
      new Set([DAP_I18N_NAME, DAP_ICON_NAME, DAP_ENTRY_NAME]),
    )),
  );
  if (
    entries[0]!.data.length > DAP_MAX_METADATA_BYTES ||
    entries[1]!.data.length > DAP_MAX_METADATA_BYTES
  ) {
    return null;
  }
  return createZip(entries);
}
