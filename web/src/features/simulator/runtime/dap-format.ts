export const DAP_SOURCE_DIR = "src";
export const DAP_SOURCE_ENTRY_NAME = "src/main.lua";
export const DAP_MANIFEST_NAME = "manifest.json";
export const DAP_ENTRY_NAME = "payload/main.lua";
export const DAP_I18N_NAME = "payload/i18n.json";
export const DAP_ICON_NAME = "payload/icons/read_0.png";
export const DAP_LOCALES = ["zh-Hans-CN", "zh-Hant-TW", "en-US"] as const;
export const DAP_APP_ID_PATTERN = /^[a-z0-9]+(?:[._-][a-z0-9]+)*$/;
export const DAP_SEMVER_PATTERN =
  /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(alpha|beta)\.[1-9]\d*)?$/;
export const DAP_MAX_APP_ID_BYTES = 32;
export const DAP_MAX_VERSION_BYTES = 31;
export const DAP_MAX_NAME_BYTES = 48;
export const DAP_MAX_CAPABILITIES = 12;
export const DAP_MAX_CAPABILITY_BYTES = 31;
export const DAP_MAX_METADATA_BYTES = 1024;
export const DAP_MAX_I18N_BYTES = 256;

const encoder = new TextEncoder();

export function dapUtf8Length(value: string): number {
  return encoder.encode(value).length;
}

export function isSafeDapPath(value: unknown): value is string {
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

function objectValue(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

function stringValue(value: unknown): value is string {
  return typeof value === "string" && value.length > 0;
}

function appIdError(value: unknown): string | null {
  if (
    !stringValue(value) ||
    dapUtf8Length(value) > DAP_MAX_APP_ID_BYTES ||
    !DAP_APP_ID_PATTERN.test(value)
  ) {
    return "appId 必须是 1–32 字节的小写命名空间标识";
  }
  return null;
}

function versionError(value: unknown): string | null {
  if (
    !stringValue(value) ||
    dapUtf8Length(value) > DAP_MAX_VERSION_BYTES ||
    !DAP_SEMVER_PATTERN.test(value)
  ) {
    return "version 必须是 1–31 字节的 SemVer";
  }
  return null;
}

function capabilitiesResult(
  value: unknown,
): { values: string[]; error: string | null } {
  if (value === undefined) {
    return { values: [], error: null };
  }
  if (!Array.isArray(value)) {
    return { values: [], error: "capabilities 必须是字符串数组" };
  }
  if (value.length > DAP_MAX_CAPABILITIES) {
    return {
      values: [],
      error: `capabilities 最多 ${DAP_MAX_CAPABILITIES} 项`,
    };
  }
  const values: string[] = [];
  for (const item of value) {
    if (
      !stringValue(item) ||
      dapUtf8Length(item) > DAP_MAX_CAPABILITY_BYTES
    ) {
      return {
        values: [],
        error: `capability 必须非空且不超过 ${DAP_MAX_CAPABILITY_BYTES} 字节`,
      };
    }
    values.push(item);
  }
  if (new Set(values).size !== values.length) {
    return { values: [], error: "capabilities 不能重复" };
  }
  return { values, error: null };
}

export function dapCapabilities(value: unknown): string[] | null {
  const result = capabilitiesResult(value);
  return result.error ? null : result.values;
}

function localizedNames(
  value: unknown,
): { names: Record<(typeof DAP_LOCALES)[number], string> | null; error: string | null } {
  const source = objectValue(value);
  if (!source) {
    return {
      names: null,
      error: "name 必须包含 zh-Hans-CN、zh-Hant-TW、en-US",
    };
  }
  const names = {} as Record<(typeof DAP_LOCALES)[number], string>;
  for (const locale of DAP_LOCALES) {
    const item = source[locale];
    if (!stringValue(item) || !item.trim()) {
      return { names: null, error: `name 缺少 ${locale}` };
    }
    const normalized = item.trim();
    if (dapUtf8Length(normalized) > DAP_MAX_NAME_BYTES) {
      return {
        names: null,
        error: `${locale} 名称超过 ${DAP_MAX_NAME_BYTES} 字节`,
      };
    }
    names[locale] = normalized;
  }
  return { names, error: null };
}

function deviceError(
  devices: unknown,
  runtime: boolean,
): string | null {
  if (!Array.isArray(devices) || devices.length === 0) {
    return "manifest.device 必须是非空数组";
  }
  let matched = false;
  for (const value of devices) {
    const device = objectValue(value);
    if (
      !device ||
      !stringValue(device.series) ||
      !stringValue(device.model) ||
      typeof device.edition !== "number" ||
      !Number.isInteger(device.edition)
    ) {
      return "manifest.device 包含无效目标";
    }
    if (
      device.series === "read" &&
      device.model === "read_0" &&
      device.edition === 1
    ) {
      matched = true;
    }
    if (device.icon !== undefined && !isSafeDapPath(device.icon)) {
      return "manifest.device.icon 必须是安全相对路径";
    }
    if (device.entry !== undefined && !isSafeDapPath(device.entry)) {
      return "manifest.device.entry 必须是安全相对路径";
    }
    if (
      runtime &&
      device.series === "read" &&
      device.model === "read_0" &&
      device.edition === 1 &&
      device.icon !== DAP_ICON_NAME
    ) {
      return `read_0 图标必须是 ${DAP_ICON_NAME}`;
    }
  }
  return matched ? null : "manifest.device 缺少 Read Pico (read/read_0/1)";
}

export function dapSourceManifestError(
  manifest: Record<string, unknown>,
): string | null {
  if (manifest.formatVersion !== 1) {
    return "manifest.json 必须使用 formatVersion 1";
  }
  const idError = appIdError(manifest.appId);
  if (idError) {
    return idError;
  }
  const semverError = versionError(manifest.version);
  if (semverError) {
    return semverError;
  }
  const names = localizedNames(manifest.name);
  if (names.error) {
    return names.error;
  }
  const sourceDeviceError = deviceError(manifest.device, false);
  if (sourceDeviceError) {
    return sourceDeviceError;
  }
  return capabilitiesResult(manifest.capabilities).error;
}

export function dapManifestError(
  manifest: Record<string, unknown>,
): string | null {
  if (manifest.formatVersion !== 1) {
    return "manifest.json 必须使用 formatVersion 1";
  }
  const idError = appIdError(manifest.appId);
  if (idError) {
    return idError;
  }
  const semverError = versionError(manifest.version);
  if (semverError) {
    return semverError;
  }
  const runtimeDeviceError = deviceError(manifest.device, true);
  if (runtimeDeviceError) {
    return runtimeDeviceError;
  }
  if (
    manifest.entry !== undefined &&
    manifest.entry !== DAP_ENTRY_NAME
  ) {
    return `manifest.entry 必须是 ${DAP_ENTRY_NAME}`;
  }
  return capabilitiesResult(manifest.capabilities).error;
}

export function dapLocalizedName(
  names: unknown,
  fallback: string,
): string {
  const result = localizedNames(names);
  if (result.names) {
    return result.names["zh-Hans-CN"];
  }
  const source = objectValue(names);
  if (source) {
    for (const locale of DAP_LOCALES) {
      const value = source[locale];
      if (stringValue(value)) {
        return value;
      }
    }
  }
  return fallback;
}

export function dapLocalizedNames(
  names: unknown,
): Record<(typeof DAP_LOCALES)[number], string> | null {
  return localizedNames(names).names;
}

export function dapIconPath(manifest: Record<string, unknown>): string {
  const devices = manifest.device;
  if (Array.isArray(devices)) {
    for (const value of devices) {
      const device = objectValue(value);
      if (device && isSafeDapPath(device.icon)) {
        return device.icon;
      }
    }
  }
  return DAP_ICON_NAME;
}

export function dapSourceIconPath(
  manifest: Record<string, unknown>,
): string | null {
  const devices = manifest.device;
  if (!Array.isArray(devices)) {
    return null;
  }
  for (const value of devices) {
    const device = objectValue(value);
    if (
      device &&
      device.series === "read" &&
      device.model === "read_0" &&
      device.edition === 1 &&
      isSafeDapPath(device.icon)
    ) {
      return device.icon;
    }
  }
  return null;
}

export function dapPayloadPath(sourcePath: string): string {
  if (sourcePath.startsWith(`${DAP_SOURCE_DIR}/`)) {
    return `payload/${sourcePath.slice(DAP_SOURCE_DIR.length + 1)}`;
  }
  if (sourcePath.startsWith("payload/")) {
    return sourcePath;
  }
  return `payload/${sourcePath}`;
}
