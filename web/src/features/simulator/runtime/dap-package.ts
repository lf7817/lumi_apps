import {
  DAP_APP_ID_PATTERN,
  DAP_ENTRY_NAME,
  DAP_ICON_NAME,
  DAP_I18N_NAME,
  DAP_MAX_I18N_BYTES,
  DAP_LOCALES,
  DAP_MANIFEST_NAME,
  DAP_MAX_APP_ID_BYTES,
  DAP_MAX_CAPABILITIES,
  DAP_MAX_CAPABILITY_BYTES,
  DAP_MAX_METADATA_BYTES,
  DAP_MAX_NAME_BYTES,
  DAP_MAX_VERSION_BYTES,
  dapManifestError,
  dapUtf8Length,
} from "./dap-format";
import { readZip } from "./zip";

export interface ParsedDapPackage {
  appId: string;
  name: string;
  version: string;
  capabilities: string[];
  main: string;
  files: Record<string, string>;
  iconDataUrl: string | null;
  fileName: string;
}

const MAX_DAP_ARCHIVE_BYTES = 16 * 1024 * 1024;
const MAX_DAP_ENTRY_SIZE = 8 * 1024 * 1024;
const MAX_DAP_TOTAL_SIZE = 24 * 1024 * 1024;
const MAX_DAP_ENTRIES = 256;
const utf8Decoder = new TextDecoder("utf-8", { fatal: true });

function decodeUtf8(bytes: Uint8Array, label: string): string {
  try {
    return utf8Decoder.decode(bytes);
  } catch {
    throw new Error(`${label} 不是有效的 UTF-8 文本`);
  }
}

function decodeJsonObject(
  bytes: Uint8Array,
  label: string,
): Record<string, unknown> {
  const text = decodeUtf8(bytes, label);
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    throw new Error(`${label} 不是有效的 JSON：${message}`);
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error(`${label} 必须是 JSON 对象`);
  }
  return parsed as Record<string, unknown>;
}

function validateI18n(i18n: Record<string, unknown>): string {
  let name = "";
  for (const locale of DAP_LOCALES) {
    const value = i18n[locale];
    if (typeof value !== "string" || !value) {
      throw new Error(`payload/i18n.json 缺少 ${locale} 名称`);
    }
    if (dapUtf8Length(value) > DAP_MAX_NAME_BYTES) {
      throw new Error(`${locale} 名称超过 ${DAP_MAX_NAME_BYTES} 字节`);
    }
    if (!name) {
      name = value;
    }
  }
  return name;
}

function encodeBase64(bytes: Uint8Array): string {
  let binary = "";
  const chunkSize = 0x8000;
  for (let offset = 0; offset < bytes.length; offset += chunkSize) {
    binary += String.fromCharCode(
      ...bytes.subarray(offset, offset + chunkSize),
    );
  }
  return btoa(binary);
}

function imageMime(bytes: Uint8Array): string {
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47
  ) {
    return "image/png";
  }
  if (
    bytes.length >= 3 &&
    bytes[0] === 0xff &&
    bytes[1] === 0xd8 &&
    bytes[2] === 0xff
  ) {
    return "image/jpeg";
  }
  if (
    bytes.length >= 12 &&
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50
  ) {
    return "image/webp";
  }
  return "application/octet-stream";
}

export async function parseDapPackage(
  bytes: Uint8Array,
  fileName = "app.dap",
): Promise<ParsedDapPackage> {
  if (bytes.length === 0) {
    throw new Error("DAP 文件为空");
  }
  if (bytes.length > MAX_DAP_ARCHIVE_BYTES) {
    throw new Error(
      `DAP 文件超过 ${MAX_DAP_ARCHIVE_BYTES / 1024 / 1024} MB`,
    );
  }

  let entries: Map<string, Uint8Array>;
  try {
    entries = await readZip(bytes, {
      maxEntries: MAX_DAP_ENTRIES,
      maxEntrySize: MAX_DAP_ENTRY_SIZE,
      maxTotalSize: MAX_DAP_TOTAL_SIZE,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    throw new Error(`无法读取 DAP 包：${message}`);
  }

  const manifestBytes = entries.get(DAP_MANIFEST_NAME);
  if (!manifestBytes) {
    throw new Error(`DAP 缺少 ${DAP_MANIFEST_NAME}`);
  }
  if (manifestBytes.length > DAP_MAX_METADATA_BYTES) {
    throw new Error(
      `${DAP_MANIFEST_NAME} 超过 ${DAP_MAX_METADATA_BYTES} 字节`,
    );
  }
  const i18nBytes = entries.get(DAP_I18N_NAME);
  if (!i18nBytes) {
    throw new Error(`DAP 缺少 ${DAP_I18N_NAME}`);
  }
  if (i18nBytes.length > DAP_MAX_I18N_BYTES) {
    throw new Error(`${DAP_I18N_NAME} 超过 ${DAP_MAX_I18N_BYTES} 字节`);
  }

  const manifest = decodeJsonObject(manifestBytes, DAP_MANIFEST_NAME);
  const i18n = decodeJsonObject(i18nBytes, DAP_I18N_NAME);
  const manifestError = dapManifestError(manifest);
  if (manifestError) {
    throw new Error(manifestError);
  }

  const appId = manifest.appId as string;
  if (
    !DAP_APP_ID_PATTERN.test(appId) ||
    dapUtf8Length(appId) > DAP_MAX_APP_ID_BYTES
  ) {
    throw new Error(
      `appId 必须符合 [a-z0-9][a-z0-9._-]* 且不超过 ${DAP_MAX_APP_ID_BYTES} 字节`,
    );
  }
  const version = manifest.version as string;
  if (dapUtf8Length(version) > DAP_MAX_VERSION_BYTES) {
    throw new Error(`version 超过 ${DAP_MAX_VERSION_BYTES} 字节`);
  }
  if (manifest.entry !== undefined && manifest.entry !== DAP_ENTRY_NAME) {
    throw new Error(`manifest.json 的 entry 必须是 ${DAP_ENTRY_NAME}`);
  }
  const capabilities: string[] = [];
  if (manifest.capabilities !== undefined) {
    if (!Array.isArray(manifest.capabilities)) {
      throw new Error("manifest.json 的 capabilities 必须是数组");
    }
    if (manifest.capabilities.length > DAP_MAX_CAPABILITIES) {
      throw new Error(
        `capabilities 最多 ${DAP_MAX_CAPABILITIES} 项`,
      );
    }
    for (const capability of manifest.capabilities) {
      if (
        typeof capability !== "string" ||
        !capability ||
        dapUtf8Length(capability) > DAP_MAX_CAPABILITY_BYTES
      ) {
        throw new Error(
          `capability 必须是非空字符串且不超过 ${DAP_MAX_CAPABILITY_BYTES} 字节`,
        );
      }
      capabilities.push(capability);
    }
    if (new Set(capabilities).size !== capabilities.length) {
      throw new Error("capabilities 不能重复");
    }
  }
  const name = validateI18n(i18n);

  const mainBytes = entries.get(DAP_ENTRY_NAME);
  if (!mainBytes) {
    throw new Error(`DAP 缺少 ${DAP_ENTRY_NAME}`);
  }
  if (mainBytes.length === 0) {
    throw new Error(`${DAP_ENTRY_NAME} 为空`);
  }
  const main = decodeUtf8(mainBytes, DAP_ENTRY_NAME);
  if (main.startsWith("LMC1")) {
    throw new Error("DAP 入口必须是明文 Lua，不支持 LMC1");
  }

  const iconBytes = entries.get(DAP_ICON_NAME);
  if (!iconBytes) {
    throw new Error(`DAP 缺少图标 ${DAP_ICON_NAME}`);
  }
  if (iconBytes.length === 0) {
    throw new Error(`${DAP_ICON_NAME} 为空`);
  }

  const files: Record<string, string> = {};
  for (const [entryName, data] of entries) {
    if (
      !entryName.startsWith("payload/") ||
      entryName === DAP_ENTRY_NAME ||
      entryName === DAP_I18N_NAME ||
      entryName === DAP_ICON_NAME ||
      data.includes(0)
    ) {
      continue;
    }
    try {
      files[entryName.slice("payload/".length)] = decodeUtf8(
        data,
        entryName,
      );
    } catch {
      // Binary package assets are not exposed through the text-file bridge.
    }
  }

  return {
    appId,
    name,
    version,
    capabilities,
    main,
    files,
    iconDataUrl: `data:${imageMime(iconBytes)};base64,${encodeBase64(iconBytes)}`,
    fileName,
  };
}
