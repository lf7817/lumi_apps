export type FileChangeHandler = (
  path: string,
  data: string | null,
) => void;

const BINARY_PREFIX = "\u0000lumi:b64:";
const textDecoder = new TextDecoder("utf-8", { fatal: true });
const textEncoder = new TextEncoder();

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

function decodeBase64(value: string): Uint8Array {
  const binary = atob(value);
  const result = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    result[index] = binary.charCodeAt(index);
  }
  return result;
}

function decodeInitial(value: string): string | Uint8Array {
  return value.startsWith(BINARY_PREFIX)
    ? decodeBase64(value.slice(BINARY_PREFIX.length))
    : value;
}

export class VirtualFileSystem {
  private readonly files = new Map<string, string | Uint8Array>();

  constructor(
    initialFiles: Record<string, string> = {},
    private readonly onChange: FileChangeHandler | null = null,
  ) {
    for (const [path, data] of Object.entries(initialFiles)) {
      this.files.set(path, decodeInitial(data));
    }
  }

  read(path: string): string | undefined {
    const value = this.files.get(path);
    if (typeof value === "string") {
      return value;
    }
    if (value) {
      return new TextDecoder().decode(value);
    }
    return undefined;
  }

  readBytes(path: string): Uint8Array | undefined {
    const value = this.files.get(path);
    if (typeof value === "string") {
      return textEncoder.encode(value);
    }
    return value ? value.slice() : undefined;
  }

  write(path: string, data: string): boolean {
    this.files.set(path, data);
    this.onChange?.(path, data);
    return true;
  }

  writeBytes(path: string, data: Uint8Array): boolean {
    const copy = data.slice();
    try {
      const decoded = textDecoder.decode(copy);
      if (!decoded.includes("\0")) {
        this.files.set(path, decoded);
        this.onChange?.(path, decoded);
        return true;
      }
    } catch {
      // Binary data is kept byte-exact and persisted in a tagged encoding.
    }
    this.files.set(path, copy);
    this.onChange?.(path, `${BINARY_PREFIX}${encodeBase64(copy)}`);
    return true;
  }

  remove(path: string): boolean {
    if (!this.files.delete(path)) {
      return false;
    }
    this.onChange?.(path, null);
    return true;
  }

  exists(path: string): boolean {
    return this.files.has(path);
  }

  list(path: string): string[] {
    const prefix = path.endsWith("/") ? path : `${path}/`;
    const entries = new Set<string>();
    for (const filePath of this.files.keys()) {
      if (!filePath.startsWith(prefix)) {
        continue;
      }
      const rest = filePath.slice(prefix.length);
      if (!rest) {
        continue;
      }
      entries.add(rest.split("/")[0]!);
    }
    return [...entries].sort((left, right) => left.localeCompare(right));
  }

  clearDirectory(path: string): string[] {
    const prefix = path.endsWith("/") ? path : `${path}/`;
    const removed: string[] = [];
    for (const filePath of [...this.files.keys()]) {
      if (filePath.startsWith(prefix)) {
        this.files.delete(filePath);
        removed.push(filePath);
      }
    }
    return removed;
  }

  entries(): Array<[string, string]> {
    return [...this.files.entries()].map(([path, value]) => [
      path,
      typeof value === "string"
        ? value
        : `${BINARY_PREFIX}${encodeBase64(value)}`,
    ]);
  }
}
