const BASE64URL =
  'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'

const PROVINCES = [
  '京',
  '津',
  '冀',
  '晋',
  '蒙',
  '辽',
  '吉',
  '黑',
  '沪',
  '苏',
  '浙',
  '皖',
  '闽',
  '赣',
  '鲁',
  '豫',
  '鄂',
  '湘',
  '粤',
  '桂',
  '琼',
  '渝',
  '川',
  '贵',
  '云',
  '藏',
  '陕',
  '甘',
  '青',
  '宁',
  '新',
] as const

export interface ParkingContact {
  phone: string
  label: string
  plate: string
}

export interface ParkingSearch {
  d?: string
  p?: string
  n?: string
  v?: string
}

function stringSearchValue(value: unknown): string | undefined {
  return typeof value === 'string' ? value : undefined
}

export function validateParkingSearch(
  search: Record<string, unknown>,
): ParkingSearch {
  return {
    d: stringSearchValue(search.d),
    p: stringSearchValue(search.p),
    n: stringSearchValue(search.n),
    v: stringSearchValue(search.v),
  }
}

export function normalizePhone(raw: unknown): string | null {
  if (typeof raw !== 'string') {
    return null
  }
  let text = raw.trim()
  if (!text) {
    return null
  }
  const plus = text.startsWith('+')
  text = text.replace(/[\s\-().]/g, '')
  if (plus) {
    if (!text.startsWith('+')) {
      return null
    }
    text = text.slice(1)
  }
  if (!/^\d+$/.test(text) || text.length < 7 || text.length > 15) {
    return null
  }
  return plus ? `+${text}` : text
}

function decodeBase64UrlBytes(raw: string): Uint8Array | null {
  if (!raw) {
    return new Uint8Array()
  }
  if (!/^[A-Za-z0-9_-]+$/.test(raw) || raw.length % 4 === 1) {
    return null
  }

  const bytes: number[] = []
  let buffer = 0
  let bitCount = 0
  for (const character of raw) {
    const value = BASE64URL.indexOf(character)
    if (value < 0) {
      return null
    }
    buffer = (buffer << 6) | value
    bitCount += 6
    while (bitCount >= 8) {
      bitCount -= 8
      bytes.push((buffer >> bitCount) & 0xff)
    }
  }
  return new Uint8Array(bytes)
}

function decodeUtf8(bytes: Uint8Array): string | null {
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes)
  } catch {
    return null
  }
}

function decodeBase64Url(raw: string): string | null {
  const bytes = decodeBase64UrlBytes(raw)
  return bytes === null ? null : decodeUtf8(bytes)
}

function normalizeLabel(raw: unknown): string | null {
  if (raw === null || raw === undefined) {
    return ''
  }
  const text = Array.from(String(raw))
    .filter((character) => {
      const code = character.codePointAt(0) ?? 0
      return code >= 32 && code !== 127
    })
    .join('')
    .trim()
  if (!text) {
    return ''
  }
  const encoder = new TextEncoder()
  if (Array.from(text).length > 8 || encoder.encode(text).byteLength > 24) {
    return null
  }
  return text
}

function normalizePlate(raw: unknown): string | null {
  if (typeof raw !== 'string') {
    return null
  }
  const text = raw.trim()
  if (!text) {
    return ''
  }
  const province = text.slice(0, 1)
  if (!PROVINCES.some((item) => item === province)) {
    return null
  }
  const remainder = text
    .slice(1)
    .toUpperCase()
    .replace(/[\s\-·•]/g, '')
  if (!/^[A-Z][A-Z0-9]{4,6}$/.test(remainder)) {
    return null
  }
  return `${province}${remainder}`
}

function decodeCompactPayload(raw: string): ParkingContact | null {
  const bytes = decodeBase64UrlBytes(raw)
  if (!bytes || bytes.length < 9) {
    return null
  }
  let position = 0
  const flags = bytes[position] ?? 0
  position += 1
  if ((flags & ~7) !== 0) {
    return null
  }
  const plus = (flags & 1) !== 0
  const hasLabel = (flags & 2) !== 0
  const hasPlate = (flags & 4) !== 0

  const nibbleAt = (index: number): number => {
    const value = bytes[position + Math.floor(index / 2)] ?? 0
    return index % 2 === 0 ? value >> 4 : value & 15
  }
  let digits = ''
  let nibbleIndex = 0
  while (nibbleIndex < 15) {
    const nibble = nibbleAt(nibbleIndex)
    if (nibble === 15) {
      break
    }
    if (nibble > 9) {
      return null
    }
    digits += String(nibble)
    nibbleIndex += 1
  }
  while (nibbleIndex < 16) {
    if (nibbleAt(nibbleIndex) !== 15) {
      return null
    }
    nibbleIndex += 1
  }
  position += 8
  const phone = normalizePhone(`${plus ? '+' : ''}${digits}`)
  if (!phone) {
    return null
  }

  let label = ''
  if (hasLabel) {
    if (position >= bytes.length) {
      return null
    }
    const length = bytes[position] ?? 0
    position += 1
    if (length < 1 || length > 24 || position + length > bytes.length) {
      return null
    }
    const text = decodeUtf8(bytes.slice(position, position + length))
    position += length
    const normalized = normalizeLabel(text)
    if (normalized === null) {
      return null
    }
    label = normalized
  }

  let plate = ''
  if (hasPlate) {
    if (position + 2 > bytes.length) {
      return null
    }
    const provinceIndex = bytes[position] ?? 0
    const length = bytes[position + 1] ?? 0
    position += 2
    if (
      provinceIndex >= PROVINCES.length ||
      length < 5 ||
      length > 7 ||
      position + length > bytes.length
    ) {
      return null
    }
    const remainder = decodeUtf8(bytes.slice(position, position + length))
    position += length
    const normalized = normalizePlate(
      `${PROVINCES[provinceIndex]}${remainder ?? ''}`,
    )
    if (!normalized) {
      return null
    }
    plate = normalized
  }

  if (position !== bytes.length) {
    return null
  }
  return { phone, label, plate }
}

export function decodeParkingContact(
  search: ParkingSearch,
): ParkingContact | null {
  if (search.d !== undefined) {
    return decodeCompactPayload(search.d)
  }

  const legacyPhone =
    search.v && search.v !== '1' ? null : normalizePhone(search.p)
  const decodedLabel =
    search.n === undefined ? '' : decodeBase64Url(search.n)
  const legacyLabel = normalizeLabel(decodedLabel)
  if (legacyPhone && legacyLabel !== null) {
    return { phone: legacyPhone, label: legacyLabel, plate: '' }
  }
  return null
}

export function formatPhone(phone: string): string {
  const plus = phone.startsWith('+')
  const digits = plus ? phone.slice(1) : phone
  let grouped = digits
  if (digits.length === 11) {
    grouped = `${digits.slice(0, 3)} ${digits.slice(3, 7)} ${digits.slice(7)}`
  } else if (digits.length > 7) {
    grouped = `${digits.slice(0, 3)} ${digits.slice(3, -4)} ${digits.slice(-4)}`
  }
  return `${plus ? '+' : ''}${grouped}`
}

export function formatPlate(plate: string): string {
  if (plate.length < 2) {
    return plate
  }
  return `${plate.slice(0, 2)}·${plate.slice(2)}`
}
