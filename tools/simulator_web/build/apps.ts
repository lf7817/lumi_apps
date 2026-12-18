import { readFile, readdir } from "node:fs/promises";
import path from "node:path";
import type { BundledApp } from "../src/protocol";
import { createZip, type ZipEntry } from "./zip.ts";

export interface AppSourceRecord {
  id: string;
  name: string;
  main: string;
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

function safeRelativePath(value: unknown): value is string {
  if (typeof value !== "string" || !value || value.startsWith("/")) {
    return false;
  }
  if (value.includes("\\") || value.includes("\0")) {
    return false;
  }
  return value
    .split("/")
    .every((part) => part !== "" && part !== "." && part !== "..");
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
      Buffer.byteLength(directory.name, "utf8") > 31
    ) {
      continue;
    }
    const appDir = path.join(appsDir, directory.name);
    let main: string;
    try {
      main = await readFile(path.join(appDir, "main.lua"), "utf8");
    } catch {
      continue;
    }

    let manifest: Record<string, unknown> = {};
    let manifestError: string | null = null;
    try {
      const raw = await readFile(path.join(appDir, "manifest.json"), "utf8");
      const parsed: unknown = JSON.parse(raw);
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        manifest = parsed as Record<string, unknown>;
      } else {
        manifestError = "manifest.json must contain a JSON object";
      }
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") {
        manifestError =
          error instanceof Error ? error.message : String(error);
      }
    }

    let iconDataUrl: string | null = null;
    const icon = manifest.icon;
    if (safeRelativePath(icon)) {
      const iconPath = path.resolve(appDir, icon);
      const appRoot = path.resolve(appDir);
      if (
        iconPath === appRoot ||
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

    const id = directory.name;
    const name =
      typeof manifest.name === "string" && manifest.name
        ? manifest.name
        : id;
    publicApps.push({
      id,
      name,
      author: typeof manifest.author === "string" ? manifest.author : "",
      description:
        typeof manifest.description === "string"
          ? manifest.description
          : "",
      hasIcon: iconDataUrl !== null,
      iconDataUrl,
      manifestError,
    });
    sources[id] = { id, name, main };
  }

  return { publicApps, sources };
}

async function collectAppFiles(
  appDir: string,
  currentDir = appDir,
  relativeParts: string[] = [],
  files: Array<{ path: string; relative: string }> = [],
): Promise<Array<{ path: string; relative: string }>> {
  const entries = await readdir(currentDir, { withFileTypes: true });
  entries.sort((left, right) => left.name.localeCompare(right.name));
  for (const entry of entries) {
    if (entry.name.startsWith(".")) {
      continue;
    }
    if (relativeParts.length === 0 && entry.name === "data") {
      continue;
    }
    const entryPath = path.join(currentDir, entry.name);
    const parts = [...relativeParts, entry.name];
    if (entry.isDirectory()) {
      await collectAppFiles(appDir, entryPath, parts, files);
    } else if (entry.isFile()) {
      files.push({ path: entryPath, relative: parts.join("/") });
    }
  }
  return files;
}

export async function buildAppArchive(
  appsDir: string,
  appId: string,
): Promise<Uint8Array | null> {
  if (!safeRelativePath(appId) || appId.includes("/")) {
    return null;
  }
  const appDir = path.join(appsDir, appId);
  try {
    await readFile(path.join(appDir, "main.lua"));
  } catch {
    return null;
  }

  const entries: ZipEntry[] = [];
  try {
    const files = await collectAppFiles(appDir);
    files.sort((left, right) =>
      left.relative.localeCompare(right.relative),
    );
    for (const file of files) {
      entries.push({
        name: `${appId}/${file.relative}`,
        data: await readFile(file.path),
      });
    }
  } catch {
    return null;
  }
  return entries.length > 0 ? createZip(entries) : null;
}
