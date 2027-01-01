import {
  EINK_PAPER_COLOR,
  mapEinkGray,
  mapLegacyGray,
} from "./eink-palette";
import type { LuaItem } from "./protocol";
import {
  SHELL_IMAGE_HEIGHT,
  SHELL_IMAGE_WIDTH,
  SHELL_SCREEN_HEIGHT,
  SHELL_SCREEN_WIDTH,
} from "./shell-geometry";

const PAPER_COLOR = 255;
const INK_COLOR = 13;

const FLUSH_COLORS: Record<string, string> = {
  fast: "#20a294",
  page: "#e2a63b",
  full: "#b77ad8",
};

const FONT_FAMILY =
  '"Hiragino Sans GB","PingFang SC","Noto Sans CJK SC","Microsoft YaHei",system-ui,sans-serif';

interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

interface RefreshRect extends Rect {
  mode: string;
  created: number;
  expires: number;
}

function rawColorFor(value: unknown): string {
  const number = Number(value);
  const raw = Number.isFinite(number)
    ? Math.max(0, Math.min(255, Math.round(number)))
    : INK_COLOR;
  return `rgb(${raw}, ${raw}, ${raw})`;
}

function normalizeRect(
  x: unknown,
  y: unknown,
  widthValue: unknown,
  heightValue: unknown,
  canvasWidth: number,
  canvasHeight: number,
): Rect {
  let px = Number(x) || 0;
  let py = Number(y) || 0;
  let pw = Number(widthValue) || 0;
  let ph = Number(heightValue) || 0;
  if (pw < 0) {
    px += pw;
    pw = -pw;
  }
  if (ph < 0) {
    py += ph;
    ph = -ph;
  }
  const left = Math.max(0, Math.floor(px));
  const top = Math.max(0, Math.floor(py));
  const right = Math.min(canvasWidth, Math.ceil(px + pw));
  const bottom = Math.min(canvasHeight, Math.ceil(py + ph));
  return {
    x: left,
    y: top,
    w: Math.max(0, right - left),
    h: Math.max(0, bottom - top),
  };
}

function roundRectPath(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  radius: unknown,
): void {
  if (w <= 0 || h <= 0) {
    return;
  }
  const r = Math.max(0, Math.min(Number(radius) || 0, w / 2, h / 2));
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.lineTo(x + w - r, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + r);
  ctx.lineTo(x + w, y + h - r);
  ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  ctx.lineTo(x + r, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - r);
  ctx.lineTo(x, y + r);
  ctx.quadraticCurveTo(x, y, x + r, y);
  ctx.closePath();
}

function drawText(
  ctx: CanvasRenderingContext2D,
  item: LuaItem,
): void {
  const x = Number(item.x) || 0;
  const y = Number(item.y) || 0;
  const size = Math.max(10, Math.min(260, Number(item.size) || 28));
  const bold = item.bold === true;
  const align = Number(item.align) || 0;
  const maxWidth =
    item.max_width === undefined || item.max_width === null
      ? null
      : Number(item.max_width);
  let text = String(item.text ?? "");
  if (!text) {
    return;
  }

  ctx.save();
  ctx.font = `400 ${size}px ${FONT_FAMILY}`;
  ctx.textBaseline = "middle";
  const drawY = y + size * 0.575;
  ctx.fillStyle = rawColorFor(item.color);
  if (align === 1) {
    ctx.textAlign = "center";
  } else if (align === 2) {
    ctx.textAlign = "right";
  } else {
    ctx.textAlign = "left";
  }

  if (maxWidth !== null && Number.isFinite(maxWidth) && maxWidth > 0) {
    let fitted = "";
    let used = 0;
    for (const character of Array.from(text)) {
      const advance = ctx.measureText(character).width;
      if (used + advance > maxWidth) {
        break;
      }
      fitted += character;
      used += advance;
    }
    text = fitted;
    if (!text) {
      ctx.restore();
      return;
    }
  }
  ctx.lineJoin = "round";
  ctx.lineWidth = bold
    ? Math.max(0.8, size * 0.045)
    : Math.max(0.25, size * 0.01);
  ctx.strokeStyle = ctx.fillStyle;
  ctx.strokeText(text, x, drawY);
  ctx.fillText(text, x, drawY);
  ctx.restore();
}

function drawIcon(ctx: CanvasRenderingContext2D, item: LuaItem): void {
  const name = String(item.name || "");
  const x = Number(item.x) || 0;
  const y = Number(item.y) || 0;
  const size = Math.max(1, Number(item.size) || 24);
  const stroke = Math.max(1, Number(item.stroke) || 2);
  const color = rawColorFor(item.color);
  const unit = size / 24;

  ctx.save();
  ctx.translate(x, y);
  ctx.scale(unit, unit);
  ctx.strokeStyle = color;
  ctx.fillStyle = color;
  ctx.lineWidth = stroke / unit;
  ctx.lineCap = "round";
  ctx.lineJoin = "round";

  const line = (x1: number, y1: number, x2: number, y2: number): void => {
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();
  };
  const polyline = (points: Array<[number, number]>): void => {
    ctx.beginPath();
    points.forEach(([px, py], index) => {
      if (index === 0) {
        ctx.moveTo(px, py);
      } else {
        ctx.lineTo(px, py);
      }
    });
    ctx.stroke();
  };
  const circle = (
    cx: number,
    cy: number,
    radius: number,
    fill = false,
  ): void => {
    ctx.beginPath();
    ctx.arc(cx, cy, radius, 0, Math.PI * 2);
    if (fill) {
      ctx.fill();
    } else {
      ctx.stroke();
    }
  };

  if (name === "back") {
    polyline([
      [15, 4.5],
      [7.5, 12],
      [15, 19.5],
    ]);
  } else if (name === "chev" || name === "next") {
    polyline([
      [9, 4.5],
      [16.5, 12],
      [9, 19.5],
    ]);
  } else if (name === "reset" || name === "refresh") {
    ctx.beginPath();
    ctx.arc(12, 12, 7.5, Math.PI * 0.2, Math.PI * 1.72);
    ctx.stroke();
    polyline([
      [15.5, 3.8],
      [16.3, 7.5],
      [12.5, 7.2],
    ]);
  } else if (name === "plus") {
    line(12, 5, 12, 19);
    line(5, 12, 19, 12);
  } else if (name === "minus") {
    line(5, 12, 19, 12);
  } else if (name === "close" || name === "x") {
    line(6, 6, 18, 18);
    line(18, 6, 6, 18);
  } else if (name === "check") {
    polyline([
      [5, 12.5],
      [10, 17],
      [19, 7],
    ]);
  } else if (name === "play") {
    ctx.beginPath();
    ctx.moveTo(8, 5);
    ctx.lineTo(19, 12);
    ctx.lineTo(8, 19);
    ctx.closePath();
    ctx.fill();
  } else if (name === "pause") {
    ctx.fillRect(6.5, 5, 4, 14);
    ctx.fillRect(13.5, 5, 4, 14);
  } else if (name === "star") {
    ctx.beginPath();
    for (let index = 0; index < 10; index += 1) {
      const radius = index % 2 === 0 ? 8.6 : 4;
      const angle = -Math.PI / 2 + (index * Math.PI) / 5;
      const px = 12 + Math.cos(angle) * radius;
      const py = 12 + Math.sin(angle) * radius;
      if (index === 0) {
        ctx.moveTo(px, py);
      } else {
        ctx.lineTo(px, py);
      }
    }
    ctx.closePath();
    ctx.fill();
  } else if (name === "clock" || name === "timer" || name === "alarm") {
    if (name === "timer") {
      line(9, 3.5, 15, 3.5);
      line(12, 3.5, 12, 6);
      line(18.5, 6.5, 20.3, 4.7);
    }
    if (name === "alarm") {
      line(4.5, 8, 2.5, 5.5);
      line(19.5, 8, 21.5, 5.5);
      line(5, 20, 3, 21.5);
      line(19, 20, 21, 21.5);
    }
    circle(12, name === "timer" ? 13.5 : 12.5, 7.5);
    polyline([
      [12, 8],
      [12, 12.5],
      [15.5, 14.5],
    ]);
  } else if (name === "bell") {
    ctx.beginPath();
    ctx.moveTo(5, 17);
    ctx.quadraticCurveTo(7, 15.5, 7, 11);
    ctx.bezierCurveTo(7, 6.8, 9, 4.5, 12, 4.5);
    ctx.bezierCurveTo(15, 4.5, 17, 6.8, 17, 11);
    ctx.quadraticCurveTo(17, 15.5, 19, 17);
    ctx.closePath();
    ctx.stroke();
    line(4, 17, 20, 17);
    ctx.beginPath();
    ctx.arc(12, 19.2, 1.8, 0, Math.PI);
    ctx.stroke();
  } else if (name === "wifi") {
    for (const radius of [4, 8.5, 13]) {
      ctx.beginPath();
      ctx.arc(12, 18, radius, Math.PI * 1.22, Math.PI * 1.78);
      ctx.stroke();
    }
    circle(12, 18, 1.5, true);
  } else if (name === "image") {
    roundRectPath(ctx, 4, 5, 16, 14, 2.5);
    ctx.stroke();
    circle(9, 10, 1.7, true);
    polyline([
      [5.5, 17],
      [10, 12.5],
      [13, 15.5],
      [15.5, 13],
      [19, 17],
    ]);
  } else if (name === "pen") {
    polyline([
      [5, 19],
      [6, 14.5],
      [16, 4.5],
      [19.5, 8],
      [9.5, 18],
    ]);
    line(14, 6.5, 17.5, 10);
  } else if (name === "calculator") {
    roundRectPath(ctx, 5, 3, 14, 18, 2.5);
    ctx.stroke();
    line(7.5, 7, 16.5, 7);
    for (const py of [11.5, 16]) {
      circle(8, py, 1.2, true);
      circle(12, py, 1.2, true);
      circle(16, py, 1.2, true);
    }
  } else if (name === "apps") {
    for (const [px, py] of [
      [5, 5],
      [13.5, 5],
      [5, 13.5],
      [13.5, 13.5],
    ] as Array<[number, number]>) {
      roundRectPath(ctx, px, py, 5.5, 5.5, 1.4);
      ctx.stroke();
    }
  } else if (name === "gomoku") {
    line(4, 8, 20, 8);
    line(4, 12.5, 20, 12.5);
    line(4, 17, 20, 17);
    line(8, 4, 8, 20);
    line(12.5, 4, 12.5, 20);
    line(17, 4, 17, 20);
    circle(12.5, 12.5, 2.8, true);
  } else if (name === "pomodoro" || name === "tomato") {
    circle(12, 13.5, 7, false);
    polyline([
      [9, 7],
      [12, 9],
      [15, 7],
    ]);
    line(12, 4.5, 12, 8);
  } else if (name === "flipclock") {
    roundRectPath(ctx, 4, 4, 16, 16, 2.5);
    ctx.stroke();
    line(4, 12, 20, 12);
    line(8, 10.5, 8, 13.5);
    line(16, 10.5, 16, 13.5);
  } else if (name === "pixelpad") {
    for (let row = 0; row < 3; row += 1) {
      for (let column = 0; column < 3; column += 1) {
        if ((row + column) % 2 === 0) {
          ctx.fillRect(5.2 + column * 5, 5.2 + row * 5, 3.6, 3.6);
        }
      }
    }
  } else if (name === "trash") {
    line(5, 7, 19, 7);
    polyline([
      [9, 7],
      [9.5, 4.5],
      [14.5, 4.5],
      [15, 7],
    ]);
    polyline([
      [7, 7],
      [8, 20],
      [16, 20],
      [17, 7],
    ]);
    line(10, 10.5, 10.5, 16.5);
    line(14, 10.5, 13.5, 16.5);
  } else if (name === "lock") {
    roundRectPath(ctx, 5.5, 10.5, 13, 9.5, 2.3);
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(12, 10.5, 4.2, Math.PI, 0);
    ctx.stroke();
    circle(12, 15, 1.2, true);
  } else {
    roundRectPath(ctx, 5, 5, 14, 14, 3);
    ctx.stroke();
    circle(12, 12, 1.8, true);
  }
  ctx.restore();
}

export class CanvasRenderer {
  private readonly fbCanvas = document.createElement("canvas");
  private readonly einkCanvas = document.createElement("canvas");
  private readonly fbCtx: CanvasRenderingContext2D;
  private readonly einkCtx: CanvasRenderingContext2D;
  private readonly displayCtx: CanvasRenderingContext2D;
  private readonly refreshCtx: CanvasRenderingContext2D;

  private viewportWidth = 684;
  private viewportHeight = 1216;
  private panelWidthValue = 684;
  private panelHeightValue = 1216;
  private barSideValue: "bottom" | "left" | "right" | "none" = "bottom";
  private barSizeValue = 34;
  private scaleValue = 0.75;
  private showRefresh = true;
  private showShell = true;
  private einkCalibrated = true;
  private refreshRects: RefreshRect[] = [];
  private refreshAnimation = 0;
  private lastRefresh: RefreshRect | null = null;
  private readonly imageCache = new Map<string, HTMLImageElement>();

  constructor(
    private readonly displayCanvas: HTMLCanvasElement,
    private readonly refreshCanvas: HTMLCanvasElement,
    private readonly deviceWrap: HTMLElement,
    private readonly deviceScreen: HTMLElement,
    private readonly onLayoutChange: () => void,
  ) {
    this.fbCtx = this.requireContext(this.fbCanvas);
    this.einkCtx = this.requireContext(this.einkCanvas);
    this.displayCtx = this.requireContext(displayCanvas);
    this.refreshCtx = this.requireContext(refreshCanvas);
    this.configure(684, 1216, 684, 1216, "bottom", 34);
  }

  private requireContext(
    canvas: HTMLCanvasElement,
  ): CanvasRenderingContext2D {
    const context = canvas.getContext("2d");
    if (!context) {
      throw new Error("Canvas 2D context is unavailable");
    }
    return context;
  }

  get width(): number {
    return this.viewportWidth;
  }

  get height(): number {
    return this.viewportHeight;
  }

  get panelWidth(): number {
    return this.panelWidthValue;
  }

  get panelHeight(): number {
    return this.panelHeightValue;
  }

  get barSide(): "bottom" | "left" | "right" | "none" {
    return this.barSideValue;
  }

  get barSize(): number {
    return this.barSizeValue;
  }

  get scale(): number {
    return this.scaleValue;
  }

  get refreshState(): RefreshRect | null {
    return this.lastRefresh;
  }

  configure(
    nextWidth: unknown,
    nextHeight: unknown,
    nextPanelWidth: unknown,
    nextPanelHeight: unknown,
    nextBarSide: unknown,
    nextBarSize: unknown,
  ): void {
    const w = Math.max(1, Math.round(Number(nextWidth) || 684));
    const h = Math.max(1, Math.round(Number(nextHeight) || 1216));
    const pw = Math.max(w, Math.round(Number(nextPanelWidth) || w));
    const ph = Math.max(h, Math.round(Number(nextPanelHeight) || h));
    const changed =
      w !== this.viewportWidth ||
      h !== this.viewportHeight ||
      pw !== this.panelWidthValue ||
      ph !== this.panelHeightValue;
    this.viewportWidth = w;
    this.viewportHeight = h;
    this.panelWidthValue = pw;
    this.panelHeightValue = ph;
    this.barSideValue =
      nextBarSide === "right" ||
      nextBarSide === "left" ||
      nextBarSide === "bottom" ||
      nextBarSide === "none"
        ? nextBarSide
        : pw > ph
          ? "right"
          : "bottom";
    this.barSizeValue = Math.max(
      0,
      Math.min(80, Math.round(Number(nextBarSize) || 34)),
    );

    for (const canvas of [this.displayCanvas, this.refreshCanvas]) {
      canvas.width = w;
      canvas.height = h;
    }
    this.fbCanvas.width = w;
    this.fbCanvas.height = h;
    this.einkCanvas.width = w;
    this.einkCanvas.height = h;
    this.fbCtx.imageSmoothingEnabled = true;
    this.einkCtx.imageSmoothingEnabled = true;
    this.displayCtx.imageSmoothingEnabled = true;
    this.fbCtx.fillStyle = rawColorFor(PAPER_COLOR);
    this.fbCtx.fillRect(0, 0, w, h);
    this.displayCtx.fillStyle = this.einkCalibrated
      ? EINK_PAPER_COLOR
      : rawColorFor(PAPER_COLOR);
    this.displayCtx.fillRect(0, 0, w, h);
    this.refreshCtx.clearRect(0, 0, w, h);
    this.refreshRects = [];
    this.lastRefresh = null;
    this.deviceScreen.classList.toggle("landscape", pw > ph);
    this.deviceScreen.classList.toggle(
      "eink-calibrated",
      this.einkCalibrated,
    );
    this.updateScale();
    if (changed) {
      this.onLayoutChange();
    }
  }

  updateScale(): void {
    const rect = this.deviceWrap.getBoundingClientRect();
    const landscape = this.panelWidthValue > this.panelHeightValue;
    const availableWidth = Math.max(
      160,
      rect.width - (this.showShell ? 16 : 48),
    );
    const availableHeight = Math.max(
      220,
      rect.height - (this.showShell ? 16 : 30),
    );
    let contentWidth = this.panelWidthValue;
    let contentHeight = this.panelHeightValue;
    if (this.showShell) {
      if (landscape) {
        contentWidth =
          this.panelWidthValue * (SHELL_IMAGE_HEIGHT / SHELL_SCREEN_HEIGHT);
        contentHeight =
          this.panelHeightValue * (SHELL_IMAGE_WIDTH / SHELL_SCREEN_WIDTH);
      } else {
        contentWidth =
          this.panelWidthValue * (SHELL_IMAGE_WIDTH / SHELL_SCREEN_WIDTH);
        contentHeight =
          this.panelHeightValue * (SHELL_IMAGE_HEIGHT / SHELL_SCREEN_HEIGHT);
      }
    }
    let nextScale = Math.min(
      availableWidth / contentWidth,
      availableHeight / contentHeight,
      1.5,
    );
    nextScale = Math.max(0.12, nextScale);
    this.scaleValue = nextScale;
    this.deviceScreen.style.width = `${this.panelWidthValue * nextScale}px`;
    this.deviceScreen.style.height = `${this.panelHeightValue * nextScale}px`;
    this.deviceScreen.style.setProperty("--scale", String(nextScale));
    this.deviceScreen.style.setProperty(
      "--panel-width",
      `${this.panelWidthValue}px`,
    );
    this.deviceScreen.style.setProperty(
      "--panel-height",
      `${this.panelHeightValue}px`,
    );
    this.deviceScreen.style.setProperty(
      "--viewport-width",
      `${this.viewportWidth}px`,
    );
    this.deviceScreen.style.setProperty(
      "--viewport-height",
      `${this.viewportHeight}px`,
    );
    this.deviceScreen.style.setProperty(
      "--bar-size",
      `${this.barSizeValue}px`,
    );
    this.deviceScreen.style.setProperty(
      "--bar-px",
      `${this.barSizeValue * nextScale}px`,
    );
    const deviceShell = this.deviceScreen.closest(".device-shell");
    if (deviceShell instanceof HTMLElement) {
      deviceShell.style.setProperty("--shell-scale", String(nextScale));
      if (this.showShell) {
        const imageScale = landscape
          ? (this.panelWidthValue * nextScale) / SHELL_SCREEN_HEIGHT
          : (this.panelWidthValue * nextScale) / SHELL_SCREEN_WIDTH;
        const faceWidth = SHELL_IMAGE_WIDTH * imageScale;
        const faceHeight = SHELL_IMAGE_HEIGHT * imageScale;
        deviceShell.style.setProperty(
          "--shell-face-width",
          `${faceWidth}px`,
        );
        deviceShell.style.setProperty(
          "--shell-face-height",
          `${faceHeight}px`,
        );
        deviceShell.style.setProperty(
          "--shell-bounds-width",
          `${landscape ? faceHeight : faceWidth}px`,
        );
        deviceShell.style.setProperty(
          "--shell-bounds-height",
          `${landscape ? faceWidth : faceHeight}px`,
        );
      }
    }
  }

  logicalPoint(
    clientX: number,
    clientY: number,
  ): { x: number; y: number } {
    const rect = this.displayCanvas.getBoundingClientRect();
    const x =
      ((clientX - rect.left) / Math.max(1, rect.width)) * this.viewportWidth;
    const y =
      ((clientY - rect.top) / Math.max(1, rect.height)) * this.viewportHeight;
    return {
      x: Math.max(0, Math.min(this.viewportWidth - 1, x)),
      y: Math.max(0, Math.min(this.viewportHeight - 1, y)),
    };
  }

  setShowRefresh(show: boolean): void {
    this.showRefresh = show;
    if (!show) {
      this.refreshCtx.clearRect(
        0,
        0,
        this.viewportWidth,
        this.viewportHeight,
      );
      this.refreshRects = [];
    }
  }

  setShellVisible(show: boolean): void {
    if (this.showShell === show) {
      return;
    }
    this.showShell = show;
    this.updateScale();
  }

  setEinkCalibrated(enabled: boolean): void {
    if (this.einkCalibrated === enabled) {
      return;
    }
    this.einkCalibrated = enabled;
    this.deviceScreen.classList.toggle("eink-calibrated", enabled);
    this.renderRegionToDisplay({
      x: 0,
      y: 0,
      w: this.viewportWidth,
      h: this.viewportHeight,
    });
  }

  dispose(): void {
    if (this.refreshAnimation) {
      cancelAnimationFrame(this.refreshAnimation);
      this.refreshAnimation = 0;
    }
    this.refreshRects = [];
    this.lastRefresh = null;
    this.refreshCtx.clearRect(
      0,
      0,
      this.viewportWidth,
      this.viewportHeight,
    );
    this.imageCache.clear();
  }

  apply(item: LuaItem): void {
    const op = item.op;
    if (op === "clear") {
      this.fbCtx.save();
      this.fbCtx.fillStyle = rawColorFor(item.color);
      this.fbCtx.fillRect(0, 0, this.viewportWidth, this.viewportHeight);
      this.fbCtx.restore();
    } else if (op === "fill") {
      const rect = this.rectFor(item);
      this.fbCtx.fillStyle = rawColorFor(item.color);
      this.fbCtx.fillRect(rect.x, rect.y, rect.w, rect.h);
    } else if (op === "rrect") {
      const rect = this.rectFor(item);
      this.fbCtx.fillStyle = rawColorFor(item.color);
      roundRectPath(
        this.fbCtx,
        rect.x,
        rect.y,
        rect.w,
        rect.h,
        item.r,
      );
      this.fbCtx.fill();
    } else if (op === "ring") {
      const rect = this.rectFor(item);
      const stroke = Math.max(0, Number(item.stroke) || 0);
      if (stroke > 0 && rect.w > 0 && rect.h > 0) {
        const inset = Math.min(stroke / 2, rect.w / 2, rect.h / 2);
        this.fbCtx.save();
        this.fbCtx.strokeStyle = rawColorFor(item.color);
        this.fbCtx.lineWidth = stroke;
        roundRectPath(
          this.fbCtx,
          rect.x + inset,
          rect.y + inset,
          Math.max(0, rect.w - stroke),
          Math.max(0, rect.h - stroke),
          Math.max(0, (Number(item.r) || 0) - inset),
        );
        this.fbCtx.stroke();
        this.fbCtx.restore();
      }
    } else if (op === "circle") {
      const radius = Math.max(0, Number(item.r) || 0);
      if (radius > 0) {
        this.fbCtx.beginPath();
        this.fbCtx.arc(
          Number(item.cx) || 0,
          Number(item.cy) || 0,
          radius,
          0,
          Math.PI * 2,
        );
        this.fbCtx.fillStyle = rawColorFor(item.color);
        this.fbCtx.fill();
      }
    } else if (op === "line") {
      this.fbCtx.save();
      this.fbCtx.strokeStyle = rawColorFor(item.color);
      this.fbCtx.lineWidth = Math.max(0.5, Number(item.stroke) || 1);
      this.fbCtx.lineCap = "round";
      this.fbCtx.lineJoin = "round";
      this.fbCtx.beginPath();
      this.fbCtx.moveTo(Number(item.x1) || 0, Number(item.y1) || 0);
      this.fbCtx.lineTo(Number(item.x2) || 0, Number(item.y2) || 0);
      this.fbCtx.stroke();
      this.fbCtx.restore();
    } else if (op === "icon") {
      drawIcon(this.fbCtx, item);
    } else if (op === "text") {
      drawText(this.fbCtx, item);
    } else if (op === "du") {
      this.invertRegion(item);
    } else if (op === "du_end") {
      this.blitToDisplay(this.rectFor(item), "fast");
    } else if (op === "image") {
      this.drawImage(item);
    } else if (op === "flush") {
      const fullWidth = item.w === undefined || item.w === null;
      const fullHeight = item.h === undefined || item.h === null;
      const rect = normalizeRect(
        item.x ?? 0,
        item.y ?? 0,
        fullWidth ? this.viewportWidth : item.w,
        fullHeight ? this.viewportHeight : item.h,
        this.viewportWidth,
        this.viewportHeight,
      );
      this.blitToDisplay(rect, String(item.mode || "page"));
    }
  }

  private drawImage(item: LuaItem): void {
    const source = String(item.data || "");
    const rect = this.rectFor(item);
    if (!source || rect.w <= 0 || rect.h <= 0) {
      return;
    }
    const cached = this.imageCache.get(source);
    if (cached) {
      if (cached.complete && cached.naturalWidth > 0) {
        this.paintImage(cached, item, rect);
      }
      return;
    }
    const image = new Image();
    this.imageCache.set(source, image);
    image.onload = () => {
      this.paintImage(image, item, rect);
      this.blitToDisplay(rect, "page");
    };
    image.onerror = () => {
      this.imageCache.delete(source);
    };
    image.src = source;
  }

  private paintImage(
    image: HTMLImageElement,
    item: LuaItem,
    rect: Rect,
  ): void {
    const sourceWidth = image.naturalWidth;
    const sourceHeight = image.naturalHeight;
    if (sourceWidth <= 0 || sourceHeight <= 0) {
      return;
    }
    const mode = String(item.fit || "fit");
    const cover = mode === "fill" || mode === "cover";
    const scale = cover
      ? Math.max(rect.w / sourceWidth, rect.h / sourceHeight)
      : Math.min(rect.w / sourceWidth, rect.h / sourceHeight);
    const targetWidth = sourceWidth * scale;
    const targetHeight = sourceHeight * scale;
    const targetX = rect.x + (rect.w - targetWidth) / 2;
    const targetY = rect.y + (rect.h - targetHeight) / 2;

    this.fbCtx.save();
    if (cover) {
      this.fbCtx.beginPath();
      this.fbCtx.rect(rect.x, rect.y, rect.w, rect.h);
      this.fbCtx.clip();
    }
    this.fbCtx.imageSmoothingEnabled = true;
    this.fbCtx.drawImage(
      image,
      targetX,
      targetY,
      targetWidth,
      targetHeight,
    );
    this.fbCtx.restore();
  }

  private rectFor(item: LuaItem): Rect {
    return normalizeRect(
      item.x,
      item.y,
      item.w,
      item.h,
      this.viewportWidth,
      this.viewportHeight,
    );
  }

  private invertRegion(item: LuaItem): void {
    const rect = this.rectFor(item);
    if (rect.w <= 0 || rect.h <= 0) {
      return;
    }
    const image = this.fbCtx.getImageData(rect.x, rect.y, rect.w, rect.h);
    const data = image.data;
    for (let index = 0; index < data.length; index += 4) {
      const luminance =
        data[index]! * 0.299 +
        data[index + 1]! * 0.587 +
        data[index + 2]! * 0.114;
      const replacement =
        luminance < 128
          ? [PAPER_COLOR, PAPER_COLOR, PAPER_COLOR]
          : [INK_COLOR, INK_COLOR, INK_COLOR];
      data[index] = replacement[0]!;
      data[index + 1] = replacement[1]!;
      data[index + 2] = replacement[2]!;
      data[index + 3] = 255;
    }
    this.fbCtx.putImageData(image, rect.x, rect.y);
  }

  private renderRegionToDisplay(rect: Rect): void {
    if (rect.w <= 0 || rect.h <= 0) {
      return;
    }
    this.einkCtx.drawImage(
      this.fbCanvas,
      rect.x,
      rect.y,
      rect.w,
      rect.h,
      rect.x,
      rect.y,
      rect.w,
      rect.h,
    );
    const image = this.einkCtx.getImageData(rect.x, rect.y, rect.w, rect.h);
    const data = image.data;
    for (let index = 0; index < data.length; index += 4) {
      const luminance =
        data[index]! * 0.299 +
        data[index + 1]! * 0.587 +
        data[index + 2]! * 0.114;
      const gray = this.einkCalibrated
        ? mapEinkGray(luminance)
        : mapLegacyGray(luminance);
      data[index] = gray;
      data[index + 1] = gray;
      data[index + 2] = gray;
      data[index + 3] = 255;
    }
    this.einkCtx.putImageData(image, rect.x, rect.y);

    this.displayCtx.save();
    this.displayCtx.beginPath();
    this.displayCtx.rect(rect.x, rect.y, rect.w, rect.h);
    this.displayCtx.clip();
    this.displayCtx.drawImage(
      this.einkCanvas,
      rect.x,
      rect.y,
      rect.w,
      rect.h,
      rect.x,
      rect.y,
      rect.w,
      rect.h,
    );
    this.displayCtx.restore();
  }

  private blitToDisplay(rect: Rect, mode: string): void {
    if (rect.w <= 0 || rect.h <= 0) {
      return;
    }
    this.renderRegionToDisplay(rect);
    this.queueRefreshHighlight(rect, mode);
  }

  private queueRefreshHighlight(rect: Rect, mode: string): void {
    const normalizedMode = ["fast", "page", "full"].includes(mode)
      ? mode
      : "page";
    const duration =
      normalizedMode === "fast" ? 190 : normalizedMode === "full" ? 330 : 250;
    const now = performance.now();
    this.refreshRects = this.refreshRects.filter(
      (entry) => entry.expires > now,
    );
    this.refreshRects.push({
      ...rect,
      mode: normalizedMode,
      created: now,
      expires: now + duration,
    });
    this.lastRefresh = {
      ...rect,
      mode: normalizedMode,
      created: now,
      expires: now + duration,
    };
    this.onLayoutChange();
    if (!this.refreshAnimation) {
      this.refreshAnimation = requestAnimationFrame((time) =>
        this.renderRefreshOverlay(time),
      );
    }
  }

  private renderRefreshOverlay(now: number): void {
    this.refreshAnimation = 0;
    this.refreshCtx.clearRect(
      0,
      0,
      this.viewportWidth,
      this.viewportHeight,
    );
    this.refreshRects = this.refreshRects.filter(
      (entry) => entry.expires > now,
    );

    if (this.showRefresh) {
      for (const entry of this.refreshRects) {
        const duration = Math.max(1, entry.expires - entry.created);
        const fade = Math.max(
          0,
          Math.min(1, (entry.expires - now) / duration),
        );
        const color = FLUSH_COLORS[entry.mode] ?? FLUSH_COLORS.page!;
        this.refreshCtx.save();
        this.refreshCtx.globalAlpha = 0.09 * fade;
        this.refreshCtx.fillStyle = color;
        this.refreshCtx.fillRect(entry.x, entry.y, entry.w, entry.h);
        this.refreshCtx.globalAlpha = Math.min(1, 0.35 + fade * 0.65);
        this.refreshCtx.strokeStyle = color;
        this.refreshCtx.lineWidth = Math.max(
          2.5,
          Math.min(4, 3 / Math.max(this.scaleValue, 0.35)),
        );
        this.refreshCtx.setLineDash([8, 6]);
        this.refreshCtx.strokeRect(
          entry.x + 1,
          entry.y + 1,
          Math.max(0, entry.w - 2),
          Math.max(0, entry.h - 2),
        );
        this.refreshCtx.restore();
      }
    }

    if (this.refreshRects.length > 0) {
      this.refreshAnimation = requestAnimationFrame((time) =>
        this.renderRefreshOverlay(time),
      );
    }
  }
}
