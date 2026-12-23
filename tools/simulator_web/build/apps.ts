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
const LOCALES = ["zh-Hans-CN", "zh-Hant-TW", "en-US"] as const;
const APP_ID_PATTERN = /^[a-z0-9][a-z0-9._-]*$/;
const ENTRY_NAME = "payload/main.lua";
const I18N_NAME = "payload/i18n.json";
const ICON_NAME = "payload/icons/read_0.png";
const encoder = new TextEncoder();

function utf8Length(value: string): number {
  return encoder.encode(value).length;
}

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

function localizedName(i18n: Record<string, unknown> | null, fallback: string) {
  if (!i18n) {
    return fallback;
  }
  for (const locale of LOCALES) {
    const value = i18n[locale];
    if (typeof value === "string" && value) {
      return value;
    }
  }
  return fallback;
}

function sourceIcon(manifest: Record<string, unknown>): string {
  const devices = manifest.device;
  if (Array.isArray(devices)) {
    for (const device of devices) {
      if (device && typeof device === "object" && !Array.isArray(device)) {
        const icon = (device as Record<string, unknown>).icon;
        if (safeRelativePath(icon)) {
          return icon;
        }
      }
    }
  }
  return ICON_NAME;
}

function manifestErrorFor(manifest: Record<string, unknown>): string | null {
  if (manifest.formatVersion !== 1) {
    return "manifest.json must use formatVersion 1";
  }
  if (typeof manifest.appId !== "string" || !manifest.appId) {
    return "manifest.json is missing appId";
  }
  if (typeof manifest.version !== "string" || !manifest.version) {
    return "manifest.json is missing version";
  }
  const devices = manifest.device;
  const matched =
    Array.isArray(devices) &&
    devices.some(
      (device) =>
        device &&
        typeof device === "object" &&
        !Array.isArray(device) &&
        (device as Record<string, unknown>).series === "read" &&
        (device as Record<string, unknown>).model === "read_0" &&
        (device as Record<string, unknown>).edition === 1 &&
        (device as Record<string, unknown>).icon === ICON_NAME,
    );
  if (!matched) {
    return "manifest.json has no Lumi read_0 device entry";
  }
  return null;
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
      main = await readFile(path.join(appDir, ENTRY_NAME), "utf8");
    } catch {
      continue;
    }

    const manifestResult = await readJsonObject(
      path.join(appDir, "manifest.json"),
    );
    const manifest = manifestResult.value ?? {};
    const i18nResult = await readJsonObject(path.join(appDir, I18N_NAME));
    const manifestError =
      manifestResult.error ??
      manifestErrorFor(manifest) ??
      i18nResult.error;

    let iconDataUrl: string | null = null;
    const icon = sourceIcon(manifest);
    if (safeRelativePath(icon)) {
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

    const id = directory.name;
    const name = localizedName(i18nResult.value, id);
    publicApps.push({
      id,
      name,
      author: "",
      description: "",
      hasIcon: iconDataUrl !== null,
      iconDataUrl,
      manifestError,
    });
    sources[id] = { id, name, main };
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
  if (!safeRelativePath(appDirName) || appDirName.includes("/")) {
    return null;
  }
  const appDir = path.join(appsDir, appDirName);
  const manifestResult = await readJsonObject(
    path.join(appDir, "manifest.json"),
  );
  const i18nResult = await readJsonObject(path.join(appDir, I18N_NAME));
  const manifest = manifestResult.value;
  const i18n = i18nResult.value;
  if (!manifest || !i18n || manifestErrorFor(manifest)) {
    return null;
  }

  const appId = manifest.appId;
  const version = manifest.version;
  if (
    typeof appId !== "string" ||
    !APP_ID_PATTERN.test(appId) ||
    utf8Length(appId) > 32 ||
    typeof version !== "string" ||
    !version ||
    utf8Length(version) > 31
  ) {
    return null;
  }
  const localized: Record<string, string> = {};
  for (const locale of LOCALES) {
    const value = i18n[locale];
    if (typeof value !== "string" || !value) {
      return null;
    }
    if (utf8Length(value) > 63) {
      return null;
    }
    localized[locale] = value;
  }
  const rawCapabilities = manifest.capabilities;
  if (rawCapabilities !== undefined && !Array.isArray(rawCapabilities)) {
    return null;
  }
  if ((rawCapabilities ?? []).length > 12) {
    return null;
  }
  const capabilities: string[] = [];
  for (const value of rawCapabilities ?? []) {
    if (
      typeof value !== "string" ||
      !value ||
      utf8Length(value) > 31
    ) {
      return null;
    }
    capabilities.push(value);
  }

  let main: Uint8Array;
  let icon: Uint8Array;
  try {
    [main, icon] = await Promise.all([
      readFile(path.join(appDir, ENTRY_NAME)),
      readFile(path.join(appDir, ICON_NAME)),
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
      new Set(["payload/i18n.json", "payload/icons/read_0.png", ENTRY_NAME]),
    )),
  );
  if (entries[0]!.data.length > 1024 || entries[1]!.data.length > 1024) {
    return null;
  }
  return createZip(entries);
}
