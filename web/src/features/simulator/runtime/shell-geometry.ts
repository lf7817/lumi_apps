export const SHELL_IMAGE_WIDTH = 1059
export const SHELL_IMAGE_HEIGHT = 1843
export const SHELL_SCREEN_X = 59
export const SHELL_SCREEN_Y = 60
export const SHELL_SCREEN_WIDTH = 931
export const SHELL_SCREEN_HEIGHT = 1655
export const SHELL_SCREEN_RADIUS = 27

export type ShellBarSide = 'bottom' | 'left' | 'right' | 'none'
export type ShellRotation = 'portrait' | 'left' | 'right'

export interface ShellCaptureLayout {
  width: number
  height: number
  rotation: ShellRotation
  screen: {
    x: number
    y: number
    width: number
    height: number
    radius: number
  }
}

export function shellCaptureLayout(
  landscape: boolean,
  barSide: ShellBarSide,
): ShellCaptureLayout {
  if (!landscape) {
    return {
      width: SHELL_IMAGE_WIDTH,
      height: SHELL_IMAGE_HEIGHT,
      rotation: 'portrait',
      screen: {
        x: SHELL_SCREEN_X,
        y: SHELL_SCREEN_Y,
        width: SHELL_SCREEN_WIDTH,
        height: SHELL_SCREEN_HEIGHT,
        radius: SHELL_SCREEN_RADIUS,
      },
    }
  }

  const rotateLeft = barSide === 'left'
  return {
    width: SHELL_IMAGE_HEIGHT,
    height: SHELL_IMAGE_WIDTH,
    rotation: rotateLeft ? 'left' : 'right',
    screen: rotateLeft
      ? {
          x: SHELL_IMAGE_HEIGHT - (SHELL_SCREEN_Y + SHELL_SCREEN_HEIGHT),
          y: SHELL_SCREEN_X,
          width: SHELL_SCREEN_HEIGHT,
          height: SHELL_SCREEN_WIDTH,
          radius: SHELL_SCREEN_RADIUS,
        }
      : {
          x: SHELL_SCREEN_Y,
          y: SHELL_IMAGE_WIDTH - (SHELL_SCREEN_X + SHELL_SCREEN_WIDTH),
          width: SHELL_SCREEN_HEIGHT,
          height: SHELL_SCREEN_WIDTH,
          radius: SHELL_SCREEN_RADIUS,
        },
  }
}
