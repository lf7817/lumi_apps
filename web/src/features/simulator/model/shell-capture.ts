import shellImageUrl from '../assets/lumi-shell.webp'
import {
  EINK_INK_COLOR,
  EINK_INK_GRAY,
  EINK_PAPER_COLOR,
} from '../runtime/eink-palette'
import type { SimUiState } from '../runtime/protocol'
import {
  SHELL_IMAGE_HEIGHT,
  SHELL_IMAGE_WIDTH,
  shellCaptureLayout,
  type ShellCaptureLayout,
} from '../runtime/shell-geometry'
import type { SimulatorScreen } from './types'

const SOFTKEY_FONT =
  '"Hiragino Sans GB", "PingFang SC", "Noto Sans CJK SC", "Microsoft YaHei", sans-serif'
const EMPTY_SOFTKEY_COLOR = `rgba(${EINK_INK_GRAY}, ${EINK_INK_GRAY}, ${EINK_INK_GRAY}, 0.38)`

export interface ShellCaptureFrame {
  image: HTMLImageElement
  gameCanvas: HTMLCanvasElement
  screen: SimulatorScreen
  luaState: Pick<SimUiState, 'keys' | 'keys_visible'>
  einkCalibrated: boolean
}

let shellImagePromise: Promise<HTMLImageElement> | null = null

export function loadShellImage(): Promise<HTMLImageElement> {
  if (typeof Image === 'undefined') {
    return Promise.reject(new Error('当前环境不支持机身外壳图片'))
  }
  if (!shellImagePromise) {
    shellImagePromise = new Promise((resolve, reject) => {
      const image = new Image()
      image.decoding = 'async'
      image.onload = () => resolve(image)
      image.onerror = () => {
        shellImagePromise = null
        reject(new Error('无法加载机身外壳图片'))
      }
      image.src = shellImageUrl
    })
  }
  return shellImagePromise
}

function roundedRectPath(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  width: number,
  height: number,
  radii: number | [number, number, number, number],
): void {
  const [topLeft, topRight, bottomRight, bottomLeft] =
    typeof radii === 'number'
      ? [radii, radii, radii, radii]
      : radii
  const limit = Math.min(width, height) / 2
  const tl = Math.max(0, Math.min(topLeft, limit))
  const tr = Math.max(0, Math.min(topRight, limit))
  const br = Math.max(0, Math.min(bottomRight, limit))
  const bl = Math.max(0, Math.min(bottomLeft, limit))

  ctx.beginPath()
  ctx.moveTo(x + tl, y)
  ctx.lineTo(x + width - tr, y)
  ctx.quadraticCurveTo(x + width, y, x + width, y + tr)
  ctx.lineTo(x + width, y + height - br)
  ctx.quadraticCurveTo(x + width, y + height, x + width - br, y + height)
  ctx.lineTo(x + bl, y + height)
  ctx.quadraticCurveTo(x, y + height, x, y + height - bl)
  ctx.lineTo(x, y + tl)
  ctx.quadraticCurveTo(x, y, x + tl, y)
  ctx.closePath()
}

function fillRoundedRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  width: number,
  height: number,
  radius: number,
  color: string,
): void {
  roundedRectPath(ctx, x, y, width, height, radius)
  ctx.fillStyle = color
  ctx.fill()
}

function drawShellImage(
  ctx: CanvasRenderingContext2D,
  image: HTMLImageElement,
  layout: ShellCaptureLayout,
): void {
  ctx.save()
  ctx.translate(layout.width / 2, layout.height / 2)
  if (layout.rotation === 'right') {
    ctx.rotate(-Math.PI / 2)
  } else if (layout.rotation === 'left') {
    ctx.rotate(Math.PI / 2)
  }
  ctx.drawImage(
    image,
    -SHELL_IMAGE_WIDTH / 2,
    -SHELL_IMAGE_HEIGHT / 2,
    SHELL_IMAGE_WIDTH,
    SHELL_IMAGE_HEIGHT,
  )
  ctx.restore()
}

function drawVerticalLabel(
  ctx: CanvasRenderingContext2D,
  label: string,
  centerX: number,
  centerY: number,
  fontSize: number,
  scale: number,
): void {
  const characters = Array.from(label)
  const spacing = fontSize * 1.08 + 2 * scale
  const totalHeight = Math.max(0, characters.length - 1) * spacing
  ctx.textAlign = 'center'
  ctx.textBaseline = 'middle'
  characters.forEach((character, index) => {
    ctx.fillText(
      character,
      centerX,
      centerY - totalHeight / 2 + index * spacing,
    )
  })
}

function drawSystemBar(
  ctx: CanvasRenderingContext2D,
  screen: SimulatorScreen,
  luaState: Pick<SimUiState, 'keys' | 'keys_visible'>,
  rect: ShellCaptureLayout['screen'],
  scaleX: number,
  scaleY: number,
  einkCalibrated: boolean,
): void {
  if (!luaState.keys_visible || screen.barSide === 'none') {
    return
  }

  const leftValue = luaState.keys[0]
  const rightValue = luaState.keys[1]
  const labels = [
    leftValue == null || leftValue === '' ? '左键' : String(leftValue),
    '首页',
    rightValue == null || rightValue === '' ? '右键' : String(rightValue),
  ]
  const empty = [
    leftValue == null || leftValue === '',
    false,
    rightValue == null || rightValue === '',
  ]
  const scale = Math.min(scaleX, scaleY)
  const fontSize = 17 * scale
  const borderWidth = 1.5 * scale
  const radius = 16 * scale
  const inkColor = einkCalibrated ? EINK_INK_COLOR : '#2a2a26'
  const emptyColor = einkCalibrated
    ? EMPTY_SOFTKEY_COLOR
    : 'rgba(42, 42, 38, 0.38)'
  ctx.font = `500 ${fontSize}px ${SOFTKEY_FONT}`

  if (screen.barSide === 'bottom') {
    const width = 120 * scale
    const height = 56 * scale
    const gap = 95 * scale
    const paddingTop = 16 * scale
    const startX = rect.x + (rect.width - (3 * width + 2 * gap)) / 2
    const top = rect.y + rect.height - screen.barSize * scaleY

    labels.forEach((label, index) => {
      const x = startX + index * (width + gap)
      const color = empty[index] ? emptyColor : inkColor
      ctx.save()
      ctx.strokeStyle = color
      ctx.lineWidth = borderWidth
      roundedRectPath(ctx, x, top, width, height, radius)
      ctx.stroke()
      ctx.restore()
      ctx.fillStyle = color
      ctx.textAlign = 'center'
      ctx.textBaseline = 'middle'
      ctx.fillText(
        label,
        x + width / 2,
        top + paddingTop + fontSize * 0.575,
        width - 4 * scale,
      )
    })
    return
  }

  const width = 34 * scale
  const height = 120 * scale
  const gap = 95 * scale
  const totalHeight = 3 * height + 2 * gap
  const startY = rect.y + (rect.height - totalHeight) / 2
  const x =
    screen.barSide === 'left'
      ? rect.x
      : rect.x + rect.width - screen.barSize * scaleX
  const radii: [number, number, number, number] =
    screen.barSide === 'left'
      ? [0, radius, radius, 0]
      : [radius, 0, 0, radius]

  labels.forEach((label, index) => {
    const y = startY + index * (height + gap)
    const color = empty[index] ? emptyColor : inkColor
    ctx.save()
    ctx.strokeStyle = color
    ctx.lineWidth = borderWidth
    roundedRectPath(ctx, x, y, width, height, radii)
    ctx.stroke()
    ctx.restore()
    ctx.fillStyle = color
    drawVerticalLabel(
      ctx,
      label,
      x + width / 2,
      y + height / 2,
      fontSize,
      scale,
    )
  })
}

export function drawShellCapture(
  ctx: CanvasRenderingContext2D,
  frame: ShellCaptureFrame,
): void {
  const layout = shellCaptureLayout(
    frame.screen.landscape,
    frame.screen.barSide,
  )
  const { screen } = layout
  ctx.clearRect(0, 0, ctx.canvas.width, ctx.canvas.height)
  drawShellImage(ctx, frame.image, layout)

  ctx.save()
  ctx.shadowColor = 'rgba(92, 101, 99, 0.22)'
  ctx.shadowBlur = 9
  ctx.shadowOffsetY = 2
  fillRoundedRect(
    ctx,
    screen.x - 5,
    screen.y - 5,
    screen.width + 10,
    screen.height + 10,
    screen.radius + 5,
    'rgba(220, 224, 223, 0.94)',
  )
  ctx.restore()
  fillRoundedRect(
    ctx,
    screen.x - 2,
    screen.y - 2,
    screen.width + 4,
    screen.height + 4,
    screen.radius + 2,
    'rgba(116, 124, 123, 0.38)',
  )

  ctx.save()
  roundedRectPath(
    ctx,
    screen.x,
    screen.y,
    screen.width,
    screen.height,
    screen.radius,
  )
  ctx.clip()
  ctx.fillStyle = frame.einkCalibrated ? EINK_PAPER_COLOR : '#ffffff'
  ctx.fillRect(screen.x, screen.y, screen.width, screen.height)

  const scaleX = screen.width / frame.screen.panelWidth
  const scaleY = screen.height / frame.screen.panelHeight
  ctx.drawImage(
    frame.gameCanvas,
    screen.x,
    screen.y,
    frame.screen.width * scaleX,
    frame.screen.height * scaleY,
  )
  drawSystemBar(
    ctx,
    frame.screen,
    frame.luaState,
    screen,
    scaleX,
    scaleY,
    frame.einkCalibrated,
  )
  ctx.restore()
}
