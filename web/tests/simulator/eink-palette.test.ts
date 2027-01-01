import { describe, expect, test } from 'vitest'
import {
  EINK_INK_GRAY,
  EINK_PAPER_GRAY,
  mapEinkGray,
  mapLegacyGray,
} from '../../src/features/simulator/runtime/eink-palette'

describe('e-ink display palette', () => {
  test('uses a calibrated off-white paper and charcoal ink range', () => {
    expect(EINK_PAPER_GRAY).toBe(220)
    expect(EINK_INK_GRAY).toBe(53)
    expect(mapEinkGray(0)).toBe(44)
    expect(mapEinkGray(255)).toBe(220)
  })

  test('matches the photographed 16-level grayscale response', () => {
    expect(
      Array.from({ length: 16 }, (_, index) =>
        mapEinkGray(index * 17),
      ),
    ).toEqual([
      44, 56, 64, 79, 94, 105, 119, 130,
      148, 161, 176, 188, 197, 205, 212, 220,
    ])
  })

  test('preserves the original white-black response when calibration is off', () => {
    expect(mapLegacyGray(0)).toBe(0)
    expect(mapLegacyGray(13)).toBe(38)
    expect(mapLegacyGray(87)).toBe(102)
    expect(mapLegacyGray(255)).toBe(255)
  })
})
