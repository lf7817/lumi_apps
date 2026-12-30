const CRC_TABLE = new Uint32Array(256);
for (let index = 0; index < 256; index += 1) {
  let value = index;
  for (let bit = 0; bit < 8; bit += 1) {
    value =
      (value & 1) !== 0 ? 0xedb88320 ^ (value >>> 1) : value >>> 1;
  }
  CRC_TABLE[index] = value >>> 0;
}

const UTF8_FLAG = 0x0800;
const DOS_TIME = 0;
const DOS_DATE = 0x0021;
const LOCAL_SIGNATURE = 0x04034b50;
const CENTRAL_SIGNATURE = 0x02014b50;
const EOCD_SIGNATURE = 0x06054b50;
const EOCD_MIN_SIZE = 22;
const MAX_COMMENT_SIZE = 0xffff;
const DEFAULT_MAX_ENTRIES = 512;
const DEFAULT_MAX_ENTRY_SIZE = 8 * 1024 * 1024;
const DEFAULT_MAX_TOTAL_SIZE = 24 * 1024 * 1024;
const encoder = new TextEncoder();
const decoder = new TextDecoder();

export function crc32(data: Uint8Array): number {
  let crc = 0xffffffff;
  for (const byte of data) {
    crc = (CRC_TABLE[(crc ^ byte) & 0xff] ?? 0) ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

export interface ZipEntry {
  name: string;
  data: Uint8Array;
}

interface PreparedEntry {
  name: Uint8Array;
  data: Uint8Array;
  crc: number;
  flags: number;
  localOffset: number;
}

export function createZip(entries: ZipEntry[]): Uint8Array {
  if (entries.length > 0xffff) {
    throw new Error("ZIP archive contains too many entries");
  }

  const prepared = entries.map((entry) => {
    const name = encoder.encode(entry.name);
    if (name.length > 0xffff) {
      throw new Error(`ZIP entry name is too long: ${entry.name}`);
    }
    return {
      name,
      data: entry.data,
      crc: crc32(entry.data),
      flags: name.some((byte) => byte >= 0x80) ? UTF8_FLAG : 0,
      localOffset: 0,
    } satisfies PreparedEntry;
  });

  let localSize = 0;
  let centralSize = 0;
  for (const entry of prepared) {
    localSize += 30 + entry.name.length + entry.data.length;
    centralSize += 46 + entry.name.length;
  }
  const output = new Uint8Array(localSize + centralSize + 22);
  const view = new DataView(output.buffer);
  let offset = 0;

  const writeU16 = (value: number): void => {
    view.setUint16(offset, value, true);
    offset += 2;
  };
  const writeU32 = (value: number): void => {
    view.setUint32(offset, value >>> 0, true);
    offset += 4;
  };
  const writeBytes = (bytes: Uint8Array): void => {
    output.set(bytes, offset);
    offset += bytes.length;
  };

  for (const entry of prepared) {
    entry.localOffset = offset;
    writeU32(0x04034b50);
    writeU16(20);
    writeU16(entry.flags);
    writeU16(0);
    writeU16(DOS_TIME);
    writeU16(DOS_DATE);
    writeU32(entry.crc);
    writeU32(entry.data.length);
    writeU32(entry.data.length);
    writeU16(entry.name.length);
    writeU16(0);
    writeBytes(entry.name);
    writeBytes(entry.data);
  }

  const centralOffset = offset;
  for (const entry of prepared) {
    writeU32(0x02014b50);
    writeU16(0x0314);
    writeU16(20);
    writeU16(entry.flags);
    writeU16(0);
    writeU16(DOS_TIME);
    writeU16(DOS_DATE);
    writeU32(entry.crc);
    writeU32(entry.data.length);
    writeU32(entry.data.length);
    writeU16(entry.name.length);
    writeU16(0);
    writeU16(0);
    writeU16(0);
    writeU16(0);
    writeU32(0o100644 << 16);
    writeU32(entry.localOffset);
    writeBytes(entry.name);
  }

  const writtenCentralSize = offset - centralOffset;
  writeU32(0x06054b50);
  writeU16(0);
  writeU16(0);
  writeU16(prepared.length);
  writeU16(prepared.length);
  writeU32(writtenCentralSize);
  writeU32(centralOffset);
  writeU16(0);
  return output;
}

export interface ReadZipOptions {
  maxEntries?: number;
  maxEntrySize?: number;
  maxTotalSize?: number;
}

function isSafeEntryName(name: string): boolean {
  if (
    !name ||
    name.startsWith("/") ||
    name.includes("\\") ||
    name.includes("\0")
  ) {
    return false;
  }
  const trimmed = name.endsWith("/") ? name.slice(0, -1) : name;
  if (!trimmed) {
    return false;
  }
  return trimmed
    .split("/")
    .every((part) => part !== "" && part !== "." && part !== "..");
}

async function inflateRaw(
  data: Uint8Array,
  expectedSize: number,
  limit: number,
): Promise<Uint8Array> {
  if (typeof DecompressionStream !== "function") {
    throw new Error("This environment does not support ZIP deflate entries");
  }
  const buffer = new ArrayBuffer(data.byteLength);
  new Uint8Array(buffer).set(data);
  const stream = new Blob([buffer])
    .stream()
    .pipeThrough(new DecompressionStream("deflate-raw"));
  const reader = stream.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) {
        break;
      }
      if (!value) {
        continue;
      }
      total += value.byteLength;
      if (total > limit || total > expectedSize) {
        await reader.cancel();
        throw new Error("ZIP entry expands beyond its declared size");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const result = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return result;
}

export async function readZip(
  archive: Uint8Array,
  options: ReadZipOptions = {},
): Promise<Map<string, Uint8Array>> {
  if (archive.length < EOCD_MIN_SIZE) {
    throw new Error("ZIP archive is too short");
  }
  const maxEntries = options.maxEntries ?? DEFAULT_MAX_ENTRIES;
  const maxEntrySize = options.maxEntrySize ?? DEFAULT_MAX_ENTRY_SIZE;
  const maxTotalSize = options.maxTotalSize ?? DEFAULT_MAX_TOTAL_SIZE;
  const view = new DataView(
    archive.buffer,
    archive.byteOffset,
    archive.byteLength,
  );
  let eocdOffset = -1;
  const minimumOffset = Math.max(
    0,
    archive.length - EOCD_MIN_SIZE - MAX_COMMENT_SIZE,
  );
  for (
    let offset = archive.length - EOCD_MIN_SIZE;
    offset >= minimumOffset;
    offset -= 1
  ) {
    if (view.getUint32(offset, true) === EOCD_SIGNATURE) {
      eocdOffset = offset;
      break;
    }
  }
  if (eocdOffset < 0) {
    throw new Error("ZIP end of central directory not found");
  }

  const diskNumber = view.getUint16(eocdOffset + 4, true);
  const centralDisk = view.getUint16(eocdOffset + 6, true);
  const entriesOnDisk = view.getUint16(eocdOffset + 8, true);
  const entryCount = view.getUint16(eocdOffset + 10, true);
  const centralSize = view.getUint32(eocdOffset + 12, true);
  const centralOffset = view.getUint32(eocdOffset + 16, true);
  if (
    diskNumber !== 0 ||
    centralDisk !== 0 ||
    entriesOnDisk !== entryCount
  ) {
    throw new Error("multi-disk ZIP archives are not supported");
  }
  if (
    entryCount === 0xffff ||
    centralOffset === 0xffffffff ||
    centralSize === 0xffffffff
  ) {
    throw new Error("ZIP64 archives are not supported");
  }
  if (entryCount > maxEntries) {
    throw new Error(`ZIP archive contains too many entries (${entryCount})`);
  }
  if (centralOffset + centralSize > eocdOffset) {
    throw new Error("ZIP central directory is out of bounds");
  }

  const files = new Map<string, Uint8Array>();
  let totalSize = 0;
  let offset = centralOffset;
  for (let index = 0; index < entryCount; index += 1) {
    if (
      offset + 46 > archive.length ||
      view.getUint32(offset, true) !== CENTRAL_SIGNATURE
    ) {
      throw new Error("ZIP central directory entry is invalid");
    }
    const flags = view.getUint16(offset + 8, true);
    const method = view.getUint16(offset + 10, true);
    const expectedCrc = view.getUint32(offset + 16, true);
    const compressedSize = view.getUint32(offset + 20, true);
    const uncompressedSize = view.getUint32(offset + 24, true);
    const nameLength = view.getUint16(offset + 28, true);
    const extraLength = view.getUint16(offset + 30, true);
    const commentLength = view.getUint16(offset + 32, true);
    const localOffset = view.getUint32(offset + 42, true);
    const nameStart = offset + 46;
    const centralEntryEnd =
      nameStart + nameLength + extraLength + commentLength;
    if (centralEntryEnd > centralOffset + centralSize) {
      throw new Error("ZIP central directory entry exceeds its section");
    }
    if ((flags & 0x01) !== 0 || (flags & 0x40) !== 0) {
      throw new Error("encrypted ZIP entries are not supported");
    }
    if (method !== 0 && method !== 8) {
      throw new Error(`unsupported ZIP compression method ${method}`);
    }
    const name = decoder.decode(
      archive.slice(nameStart, nameStart + nameLength),
    );
    if (!isSafeEntryName(name)) {
      throw new Error(`unsafe ZIP entry name: ${name}`);
    }
    if (
      localOffset + 30 > archive.length ||
      view.getUint32(localOffset, true) !== LOCAL_SIGNATURE
    ) {
      throw new Error(`ZIP local header is invalid for ${name}`);
    }
    const localNameLength = view.getUint16(localOffset + 26, true);
    const localExtraLength = view.getUint16(localOffset + 28, true);
    const localName = decoder.decode(
      archive.slice(
        localOffset + 30,
        localOffset + 30 + localNameLength,
      ),
    );
    if (localName !== name) {
      throw new Error(`ZIP local header name mismatch for ${name}`);
    }
    const dataStart =
      localOffset + 30 + localNameLength + localExtraLength;
    const dataEnd = dataStart + compressedSize;
    if (
      dataEnd > centralOffset ||
      uncompressedSize > maxEntrySize ||
      (method === 0 && compressedSize !== uncompressedSize)
    ) {
      throw new Error(`ZIP entry is invalid for ${name}`);
    }
    totalSize += uncompressedSize;
    if (totalSize > maxTotalSize) {
      throw new Error("ZIP archive expands beyond the allowed size");
    }
    const compressed = archive.slice(dataStart, dataEnd);
    const data =
      method === 0
        ? compressed
        : await inflateRaw(compressed, uncompressedSize, maxEntrySize);
    if (data.length !== uncompressedSize) {
      throw new Error(`ZIP size mismatch for ${name}`);
    }
    if (crc32(data) !== expectedCrc) {
      throw new Error(`ZIP CRC mismatch for ${name}`);
    }
    if (name.endsWith("/")) {
      offset = centralEntryEnd;
      continue;
    }
    if (files.has(name)) {
      throw new Error(`duplicate ZIP entry: ${name}`);
    }
    files.set(name, data);
    offset = centralEntryEnd;
  }
  return files;
}
