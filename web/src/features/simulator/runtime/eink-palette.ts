const EINK_RESPONSE: Array<[number, number]> = [
  [0, 44],
  [17, 56],
  [34, 64],
  [51, 79],
  [68, 94],
  [85, 105],
  [102, 119],
  [119, 130],
  [136, 148],
  [153, 161],
  [170, 176],
  [187, 188],
  [204, 197],
  [221, 205],
  [238, 212],
  [255, 220],
]

const LEGACY_RESPONSE: Array<[number, number]> = [
  [0, 0],
  [13, 38],
  [87, 102],
  [153, 166],
  [170, 185],
  [187, 216],
  [204, 232],
  [255, 255],
]

function buildLut(response: Array<[number, number]>): Uint8Array {
  const lut = new Uint8Array(256)
  for (let value = 0; value < 256; value += 1) {
    let mapped = value
    for (let index = 1; index < response.length; index += 1) {
      const [leftValue, leftGray] = response[index - 1]!
      const [rightValue, rightGray] = response[index]!
      if (value <= rightValue) {
        const ratio =
          rightValue === leftValue
            ? 0
            : (value - leftValue) / (rightValue - leftValue)
        mapped = leftGray + (rightGray - leftGray) * ratio
        break
      }
    }
    lut[value] = Math.round(mapped)
  }
  return lut
}

const EINK_LUT = buildLut(EINK_RESPONSE)
const LEGACY_LUT = buildLut(LEGACY_RESPONSE)

export const EINK_PAPER_GRAY = EINK_LUT[255]!
export const EINK_INK_GRAY = EINK_LUT[13]!
export const EINK_PAPER_COLOR = `rgb(${EINK_PAPER_GRAY}, ${EINK_PAPER_GRAY}, ${EINK_PAPER_GRAY})`
export const EINK_INK_COLOR = `rgb(${EINK_INK_GRAY}, ${EINK_INK_GRAY}, ${EINK_INK_GRAY})`

export function mapEinkGray(value: number): number {
  const normalized = Math.max(0, Math.min(255, Math.round(value)))
  return EINK_LUT[normalized]!
}

export function mapLegacyGray(value: number): number {
  const normalized = Math.max(0, Math.min(255, Math.round(value)))
  return LEGACY_LUT[normalized]!
}
