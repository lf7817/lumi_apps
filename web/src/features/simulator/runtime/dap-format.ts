export const DAP_MANIFEST_NAME = "manifest.json";
export const DAP_ENTRY_NAME = "payload/main.lua";
export const DAP_I18N_NAME = "payload/i18n.json";
export const DAP_ICON_NAME = "payload/icons/read_0.png";
export const DAP_LOCALES = ["zh-Hans-CN", "zh-Hant-TW", "en-US"] as const;
export const DAP_APP_ID_PATTERN = /^[a-z0-9][a-z0-9._-]*$/;
export const DAP_MAX_APP_ID_BYTES = 32;
export const DAP_MAX_VERSION_BYTES = 31;
export const DAP_MAX_NAME_BYTES = 63;
export const DAP_MAX_CAPABILITIES = 12;
export const DAP_MAX_CAPABILITY_BYTES = 31;
export const DAP_MAX_METADATA_BYTES = 1024;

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

export function dapLocalizedName(
  i18n: Record<string, unknown> | null,
  fallback: string,
): string {
  if (!i18n) {
    return fallback;
  }
  for (const locale of DAP_LOCALES) {
    const value = i18n[locale];
    if (typeof value === "string" && value) {
      return value;
    }
  }
  return fallback;
}

export function dapIconPath(manifest: Record<string, unknown>): string {
  const devices = manifest.device;
  if (Array.isArray(devices)) {
    for (const device of devices) {
      if (device && typeof device === "object" && !Array.isArray(device)) {
        const icon = (device as Record<string, unknown>).icon;
        if (isSafeDapPath(icon)) {
          return icon;
        }
      }
    }
  }
  return DAP_ICON_NAME;
}

export function dapManifestError(
  manifest: Record<string, unknown>,
): string | null {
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
        (device as Record<string, unknown>).icon === DAP_ICON_NAME,
    );
  if (!matched) {
    return "manifest.json has no Lumi read_0 device entry";
  }
  return null;
}
