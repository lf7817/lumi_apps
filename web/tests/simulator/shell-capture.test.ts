import { describe, expect, test } from 'vitest'
import { shellCaptureLayout } from '../../src/features/simulator/runtime/shell-geometry'

describe('shell capture layout', () => {
  test('keeps the portrait shell and screen proportions', () => {
    expect(shellCaptureLayout(false, 'bottom')).toEqual({
      width: 1059,
      height: 1843,
      rotation: 'portrait',
      screen: {
        x: 59,
        y: 60,
        width: 931,
        height: 1655,
        radius: 27,
      },
    })
  })

  test('rotates the landscape shell to the matching soft-key side', () => {
    expect(shellCaptureLayout(true, 'right')).toEqual({
      width: 1843,
      height: 1059,
      rotation: 'right',
      screen: {
        x: 60,
        y: 69,
        width: 1655,
        height: 931,
        radius: 27,
      },
    })
    expect(shellCaptureLayout(true, 'left')).toEqual({
      width: 1843,
      height: 1059,
      rotation: 'left',
      screen: {
        x: 128,
        y: 59,
        width: 1655,
        height: 931,
        radius: 27,
      },
    })
  })
})
