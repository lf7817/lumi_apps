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
const encoder = new TextEncoder();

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
    writeU16(20);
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
    writeU32(0);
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
