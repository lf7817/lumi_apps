const PAPER_COLOR = 255;
const INK_COLOR = 13;
const GRAY_RESPONSE = [
  [0, 0],
  [13, 38],
  [87, 102],
  [153, 166],
  [170, 185],
  [187, 216],
  [204, 232],
  [255, 255],
];

const FLUSH_COLORS = {
  fast: "#20a294",
  page: "#e2a63b",
  full: "#b77ad8",
};

const FONT_FAMILY =
  '"Hiragino Sans GB","PingFang SC","Noto Sans CJK SC","Microsoft YaHei",system-ui,sans-serif';

const DEFAULT_STATE = {
  keys: [null, null],
  keys_visible: true,
  drag_mode: false,
  timer_ms: 0,
  keep_awake: false,
  dark: false,
  orientation: "portrait",
};

const fbCanvas = document.createElement("canvas");
const dom = {};
let apps = [];
let serverInfo = {};
let currentApp = null;
let generation = -1;
let revision = -1;
let stateEpoch = 0;
let width = 684;
let height = 1216;
let panelWidth = 684;
let panelHeight = 1216;
let barSide = "bottom";
let barSize = 34;
let scale = 0.75;
let uiState = structuredClone(DEFAULT_STATE);
let currentError = null;
let appExited = false;
let autoReload = true;
let soundEnabled = true;
let showRefresh = true;
let pollRunning = false;
let pollAbortController = null;
let applyQueue = Promise.resolve();
let eventQueue = Promise.resolve();
let inputQueue = [];
let activeInput = null;
let pointerState = null;
let pointerId = null;
let fbCtx = null;
let displayCtx = null;
let refreshCtx = null;
let refreshRects = [];
let refreshAnimation = 0;
let uiUpdateQueued = false;
let toastTimer = 0;
let audioContext = null;
let activeAudioNodes = new Set();
let lastRefresh = null;
let hoverPoint = null;

function byId(id) {
  return document.getElementById(id);
}

function cacheDom() {
  const ids = [
    "appSelect",
    "appIcon",
    "appName",
    "appDescription",
    "manifestWarning",
    "downloadAppLink",
    "refreshAppsBtn",
    "orientationGroup",
    "reloadBtn",
    "clearDataBtn",
    "autoReloadToggle",
    "refreshToggle",
    "soundToggle",
    "clearLogBtn",
    "logList",
    "luaInfo",
    "connectionDot",
    "stage",
    "deviceWrap",
    "deviceScreen",
    "displayCanvas",
    "refreshCanvas",
    "errorOverlay",
    "exitOverlay",
    "relaunchBtn",
    "systemBar",
    "softLeft",
    "softHome",
    "softRight",
    "screenMeta",
    "dragPill",
    "timerPill",
    "pointerCoords",
    "refreshInfo",
    "toast",
    "inputModal",
    "inputForm",
    "inputTitle",
    "inputField",
    "inputCancel",
  ];
  for (const id of ids) {
    dom[id] = byId(id);
  }
}

function loadBoolean(key, fallback) {
  try {
    const value = localStorage.getItem(key);
    if (value === null) {
      return fallback;
    }
    return value === "1";
  } catch {
    return fallback;
  }
}

function saveBoolean(key, value) {
  try {
    localStorage.setItem(key, value ? "1" : "0");
  } catch {
    // localStorage can be unavailable in restricted browser modes.
  }
}

function loadString(key, fallback) {
  try {
    return localStorage.getItem(key) || fallback;
  } catch {
    return fallback;
  }
}

function saveString(key, value) {
  try {
    localStorage.setItem(key, value);
  } catch {
    // Ignore storage errors.
  }
}

function sleep(milliseconds) {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

function formatTime(date = new Date()) {
  return [date.getHours(), date.getMinutes(), date.getSeconds()]
    .map((part) => String(part).padStart(2, "0"))
    .join(":");
}

function appendLog(level, text) {
  if (!dom.logList) {
    return;
  }
  const entry = document.createElement("div");
  entry.className = `log-entry log-${level}`;
  const time = document.createElement("span");
  time.className = "log-time";
  time.textContent = formatTime();
  const message = document.createElement("span");
  message.className = "log-message";
  message.textContent = String(text);
  entry.append(time, message);
  dom.logList.append(entry);
  while (dom.logList.childElementCount > 400) {
    dom.logList.firstElementChild.remove();
  }
  dom.logList.scrollTop = dom.logList.scrollHeight;
}

function clearLog() {
  dom.logList.replaceChildren();
}

function setConnection(status) {
  dom.connectionDot.className = `status-dot ${status}`;
  const labels = {
    online: "已连接",
    connecting: "正在连接",
    retrying: "正在重试",
    offline: "连接断开",
  };
  dom.connectionDot.title = labels[status] || status;
}

function showToast(text) {
  window.clearTimeout(toastTimer);
  dom.toast.textContent = text;
  dom.toast.classList.remove("hidden");
  toastTimer = window.setTimeout(() => {
    dom.toast.classList.add("hidden");
  }, 2400);
}

function colorFor(value) {
  const number = Number(value);
  const raw = Number.isFinite(number)
    ? Math.max(0, Math.min(255, Math.round(number)))
    : INK_COLOR;
  let gray = raw;
  for (let index = 1; index < GRAY_RESPONSE.length; index += 1) {
    const [leftValue, leftGray] = GRAY_RESPONSE[index - 1];
    const [rightValue, rightGray] = GRAY_RESPONSE[index];
    if (raw <= rightValue) {
      const ratio =
        rightValue === leftValue
          ? 0
          : (raw - leftValue) / (rightValue - leftValue);
      gray = leftGray + (rightGray - leftGray) * ratio;
      break;
    }
  }
  return `rgb(${gray}, ${gray}, ${gray})`;
}

function normalizeRect(x, y, widthValue, heightValue) {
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
  const right = Math.min(width, Math.ceil(px + pw));
  const bottom = Math.min(height, Math.ceil(py + ph));
  return {
    x: left,
    y: top,
    w: Math.max(0, right - left),
    h: Math.max(0, bottom - top),
  };
}

function roundRectPath(ctx, x, y, w, h, radius) {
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

function configureCanvas(
  nextWidth,
  nextHeight,
  nextPanelWidth,
  nextPanelHeight,
  nextBarSide,
  nextBarSize,
) {
  const w = Math.max(1, Math.round(Number(nextWidth) || 684));
  const h = Math.max(1, Math.round(Number(nextHeight) || 1216));
  const pw = Math.max(w, Math.round(Number(nextPanelWidth) || w));
  const ph = Math.max(h, Math.round(Number(nextPanelHeight) || h));
  const changed =
    w !== width ||
    h !== height ||
    pw !== panelWidth ||
    ph !== panelHeight;
  width = w;
  height = h;
  panelWidth = pw;
  panelHeight = ph;
  barSide =
    nextBarSide === "right" || nextBarSide === "bottom" || nextBarSide === "none"
      ? nextBarSide
      : panelWidth > panelHeight
        ? "right"
        : "bottom";
  barSize = Math.max(0, Math.min(80, Math.round(Number(nextBarSize) || 34)));

  for (const canvas of [dom.displayCanvas, dom.refreshCanvas]) {
    canvas.width = width;
    canvas.height = height;
  }

  fbCanvas.width = width;
  fbCanvas.height = height;
  fbCtx = fbCanvas.getContext("2d");
  displayCtx = dom.displayCanvas.getContext("2d");
  refreshCtx = dom.refreshCanvas.getContext("2d");
  fbCtx.imageSmoothingEnabled = true;
  displayCtx.imageSmoothingEnabled = true;

  fbCtx.fillStyle = colorFor(PAPER_COLOR);
  fbCtx.fillRect(0, 0, width, height);
  displayCtx.fillStyle = colorFor(PAPER_COLOR);
  displayCtx.fillRect(0, 0, width, height);
  refreshCtx.clearRect(0, 0, width, height);
  refreshRects = [];
  lastRefresh = null;
  dom.deviceScreen.classList.toggle("landscape", panelWidth > panelHeight);

  updateScale();
  if (changed) {
    scheduleChromeUpdate();
  }
}

function updateScale() {
  if (!dom.deviceWrap) {
    return;
  }
  const rect = dom.deviceWrap.getBoundingClientRect();
  const availableWidth = Math.max(180, rect.width - 48);
  const availableHeight = Math.max(240, rect.height - 30);
  scale = Math.min(
    availableWidth / panelWidth,
    availableHeight / panelHeight,
    1.5,
  );
  scale = Math.max(0.12, scale);
  dom.deviceScreen.style.width = `${panelWidth * scale}px`;
  dom.deviceScreen.style.height = `${panelHeight * scale}px`;
  dom.deviceScreen.style.setProperty("--scale", String(scale));
  dom.deviceScreen.style.setProperty("--panel-width", `${panelWidth}px`);
  dom.deviceScreen.style.setProperty("--panel-height", `${panelHeight}px`);
  dom.deviceScreen.style.setProperty("--viewport-width", `${width}px`);
  dom.deviceScreen.style.setProperty("--viewport-height", `${height}px`);
  dom.deviceScreen.style.setProperty("--bar-size", `${barSize}px`);
  dom.deviceScreen.style.setProperty("--bar-px", `${barSize * scale}px`);
}

function drawIcon(ctx, item) {
  const name = String(item.name || "");
  const x = Number(item.x) || 0;
  const y = Number(item.y) || 0;
  const size = Math.max(1, Number(item.size) || 24);
  const stroke = Math.max(1, Number(item.stroke) || 2);
  const color = colorFor(item.color);
  const unit = size / 24;

  ctx.save();
  ctx.translate(x, y);
  ctx.scale(unit, unit);
  ctx.strokeStyle = color;
  ctx.fillStyle = color;
  ctx.lineWidth = stroke / unit;
  ctx.lineCap = "round";
  ctx.lineJoin = "round";

  const line = (x1, y1, x2, y2) => {
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();
  };
  const polyline = (points) => {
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
  const circle = (cx, cy, radius, fill = false) => {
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
    ]) {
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

function drawText(ctx, item) {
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
  ctx.fillStyle = colorFor(item.color);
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

function invertRegion(item) {
  const rect = normalizeRect(item.x, item.y, item.w, item.h);
  if (rect.w <= 0 || rect.h <= 0) {
    return;
  }
  const image = fbCtx.getImageData(rect.x, rect.y, rect.w, rect.h);
  const data = image.data;
  for (let index = 0; index < data.length; index += 4) {
    const luminance =
      data[index] * 0.299 + data[index + 1] * 0.587 + data[index + 2] * 0.114;
    const replacement =
      luminance < 128
        ? [PAPER_COLOR, PAPER_COLOR, PAPER_COLOR]
        : [INK_COLOR, INK_COLOR, INK_COLOR];
    data[index] = replacement[0];
    data[index + 1] = replacement[1];
    data[index + 2] = replacement[2];
    data[index + 3] = 255;
  }
  fbCtx.putImageData(image, rect.x, rect.y);
}

function queueRefreshHighlight(rect, mode) {
  const normalizedMode = ["fast", "page", "full"].includes(mode) ? mode : "page";
  const duration =
    normalizedMode === "fast" ? 190 : normalizedMode === "full" ? 330 : 250;
  const now = performance.now();
  refreshRects = refreshRects.filter((entry) => entry.expires > now);
  refreshRects.push({
    ...rect,
    mode: normalizedMode,
    created: now,
    expires: now + duration,
  });
  lastRefresh = { ...rect, mode: normalizedMode };
  scheduleChromeUpdate();
  if (!refreshAnimation) {
    refreshAnimation = requestAnimationFrame(renderRefreshOverlay);
  }
}

function renderRefreshOverlay(now) {
  refreshAnimation = 0;
  if (!refreshCtx) {
    return;
  }
  refreshCtx.clearRect(0, 0, width, height);
  refreshRects = refreshRects.filter((entry) => entry.expires > now);

  if (showRefresh) {
    for (const entry of refreshRects) {
      const duration = Math.max(1, entry.expires - entry.created);
      const fade = Math.max(0, Math.min(1, (entry.expires - now) / duration));
      const color = FLUSH_COLORS[entry.mode] || FLUSH_COLORS.page;
      refreshCtx.save();
      refreshCtx.globalAlpha = 0.09 * fade;
      refreshCtx.fillStyle = color;
      refreshCtx.fillRect(entry.x, entry.y, entry.w, entry.h);
      refreshCtx.globalAlpha = Math.min(1, 0.35 + fade * 0.65);
      refreshCtx.strokeStyle = color;
      refreshCtx.lineWidth = Math.max(2.5, Math.min(4, 3 / Math.max(scale, 0.35)));
      refreshCtx.setLineDash([8, 6]);
      refreshCtx.strokeRect(
        entry.x + 1,
        entry.y + 1,
        Math.max(0, entry.w - 2),
        Math.max(0, entry.h - 2),
      );
      refreshCtx.restore();
    }
  }

  if (refreshRects.length > 0) {
    refreshAnimation = requestAnimationFrame(renderRefreshOverlay);
  }
}

function blitToDisplay(rect, mode) {
  if (rect.w <= 0 || rect.h <= 0) {
    return;
  }
  displayCtx.save();
  displayCtx.beginPath();
  displayCtx.rect(rect.x, rect.y, rect.w, rect.h);
  displayCtx.clip();
  displayCtx.drawImage(
    fbCanvas,
    rect.x,
    rect.y,
    rect.w,
    rect.h,
    rect.x,
    rect.y,
    rect.w,
    rect.h,
  );
  displayCtx.restore();
  queueRefreshHighlight(rect, mode);
}

function applyDrawOperation(item) {
  if (!fbCtx) {
    return;
  }
  const op = item.op;
  if (op === "clear") {
    fbCtx.save();
    fbCtx.fillStyle = colorFor(item.color);
    fbCtx.fillRect(0, 0, width, height);
    fbCtx.restore();
  } else if (op === "fill") {
    const rect = normalizeRect(item.x, item.y, item.w, item.h);
    fbCtx.fillStyle = colorFor(item.color);
    fbCtx.fillRect(rect.x, rect.y, rect.w, rect.h);
  } else if (op === "rrect") {
    const rect = normalizeRect(item.x, item.y, item.w, item.h);
    fbCtx.fillStyle = colorFor(item.color);
    roundRectPath(fbCtx, rect.x, rect.y, rect.w, rect.h, item.r);
    fbCtx.fill();
  } else if (op === "ring") {
    const rect = normalizeRect(item.x, item.y, item.w, item.h);
    const stroke = Math.max(0, Number(item.stroke) || 0);
    if (stroke > 0 && rect.w > 0 && rect.h > 0) {
      const inset = Math.min(stroke / 2, rect.w / 2, rect.h / 2);
      fbCtx.save();
      fbCtx.strokeStyle = colorFor(item.color);
      fbCtx.lineWidth = stroke;
      roundRectPath(
        fbCtx,
        rect.x + inset,
        rect.y + inset,
        Math.max(0, rect.w - stroke),
        Math.max(0, rect.h - stroke),
        Math.max(0, (Number(item.r) || 0) - inset),
      );
      fbCtx.stroke();
      fbCtx.restore();
    }
  } else if (op === "circle") {
    const radius = Math.max(0, Number(item.r) || 0);
    if (radius > 0) {
      fbCtx.beginPath();
      fbCtx.arc(
        Number(item.cx) || 0,
        Number(item.cy) || 0,
        radius,
        0,
        Math.PI * 2,
      );
      fbCtx.fillStyle = colorFor(item.color);
      fbCtx.fill();
    }
  } else if (op === "line") {
    fbCtx.save();
    fbCtx.strokeStyle = colorFor(item.color);
    fbCtx.lineWidth = Math.max(0.5, Number(item.stroke) || 1);
    fbCtx.lineCap = "round";
    fbCtx.lineJoin = "round";
    fbCtx.beginPath();
    fbCtx.moveTo(Number(item.x1) || 0, Number(item.y1) || 0);
    fbCtx.lineTo(Number(item.x2) || 0, Number(item.y2) || 0);
    fbCtx.stroke();
    fbCtx.restore();
  } else if (op === "icon") {
    drawIcon(fbCtx, item);
  } else if (op === "text") {
    drawText(fbCtx, item);
  } else if (op === "du") {
    invertRegion(item);
  } else if (op === "du_end") {
    const rect = normalizeRect(item.x, item.y, item.w, item.h);
    blitToDisplay(rect, "fast");
  } else if (op === "flush") {
    const fullWidth = item.w === undefined || item.w === null;
    const fullHeight = item.h === undefined || item.h === null;
    const rect = normalizeRect(
      item.x ?? 0,
      item.y ?? 0,
      fullWidth ? width : item.w,
      fullHeight ? height : item.h,
    );
    blitToDisplay(rect, item.mode || "page");
  }
}

function normalizedState(raw, fallback = uiState) {
  const next = {
    ...fallback,
    ...(raw && typeof raw === "object" ? raw : {}),
  };
  const keys = Array.isArray(next.keys) ? next.keys : [null, null];
  next.keys = [keys[0] ?? null, keys[1] ?? null];
  next.keys_visible = next.keys_visible !== false;
  next.drag_mode = next.drag_mode === true;
  next.timer_ms = Math.max(0, Number(next.timer_ms) || 0);
  return next;
}

function applyStateItem(item) {
  uiState = normalizedState(item, uiState);
  scheduleChromeUpdate();
}

function setErrorOverlay(message) {
  currentError = message || null;
  if (!currentError) {
    dom.errorOverlay.classList.add("hidden");
    dom.errorOverlay.textContent = "";
    return;
  }
  const firstLine = String(currentError).split("\n")[0];
  dom.errorOverlay.textContent = `运行错误：${firstLine}`;
  dom.errorOverlay.classList.remove("hidden");
}

function setExitOverlay(exited) {
  appExited = Boolean(exited);
  dom.exitOverlay.classList.toggle("hidden", !appExited);
}

function normalizeInputOptions(options) {
  const value = options && typeof options === "object" ? options : {};
  return {
    title: String(value.title || "输入"),
    value: String(value.value ?? ""),
    placeholder: String(value.placeholder || ""),
    maxLength: Math.max(0, Number(value.max_len) || 0),
    password: value.password === true,
  };
}

function showNextInput() {
  if (activeInput || inputQueue.length === 0) {
    return;
  }
  activeInput = inputQueue.shift();
  dom.inputTitle.textContent = activeInput.title;
  dom.inputField.value = activeInput.value;
  dom.inputField.placeholder = activeInput.placeholder;
  dom.inputField.type = activeInput.password ? "password" : "text";
  if (activeInput.maxLength > 0) {
    dom.inputField.maxLength = activeInput.maxLength;
  } else {
    dom.inputField.removeAttribute("maxlength");
  }
  dom.inputModal.classList.remove("hidden");
  window.setTimeout(() => {
    dom.inputField.focus();
    dom.inputField.select();
  }, 0);
}

function enqueueInput(options) {
  inputQueue.push(normalizeInputOptions(options));
  showNextInput();
}

function finishInput(ok) {
  if (!activeInput) {
    return;
  }
  const text = ok ? dom.inputField.value : "";
  activeInput = null;
  dom.inputModal.classList.add("hidden");
  enqueueEvent({ cmd: "input", ok, text });
  appendLog("event", ok ? `输入框确认：${text}` : "输入框取消");
  showNextInput();
}

function ensureAudio() {
  if (!soundEnabled) {
    return null;
  }
  const AudioCtor = window.AudioContext || window.webkitAudioContext;
  if (!AudioCtor) {
    return null;
  }
  if (!audioContext) {
    audioContext = new AudioCtor();
  }
  if (audioContext.state === "suspended") {
    audioContext.resume().catch(() => {});
  }
  return audioContext;
}

function scheduleTone(frequency, delaySeconds, durationSeconds) {
  const context = ensureAudio();
  if (!context) {
    return;
  }
  const oscillator = context.createOscillator();
  const gain = context.createGain();
  const start = context.currentTime + delaySeconds;
  const end = start + durationSeconds;
  oscillator.type = "sine";
  oscillator.frequency.setValueAtTime(frequency, start);
  gain.gain.setValueAtTime(0.0001, start);
  gain.gain.exponentialRampToValueAtTime(0.075, start + 0.012);
  gain.gain.setValueAtTime(0.075, Math.max(start + 0.013, end - 0.02));
  gain.gain.exponentialRampToValueAtTime(0.0001, end);
  oscillator.connect(gain);
  gain.connect(context.destination);
  oscillator.start(start);
  oscillator.stop(end + 0.02);
  activeAudioNodes.add(oscillator);
  oscillator.onended = () => {
    activeAudioNodes.delete(oscillator);
  };
}

function stopAudio() {
  for (const oscillator of activeAudioNodes) {
    try {
      oscillator.stop();
    } catch {
      // The oscillator may already have ended.
    }
  }
  activeAudioNodes.clear();
}

function handleAudio(item) {
  if (!soundEnabled) {
    return;
  }
  if (item.action === "stop") {
    stopAudio();
  } else if (item.action === "tick") {
    scheduleTone(3600, 0, 0.08);
  } else if (item.action === "chime") {
    scheduleTone(880, 0, 0.13);
    scheduleTone(1320, 0.13, 0.18);
  } else if (item.action === "beep") {
    const frequency = Math.max(200, Math.min(8000, Number(item.freq) || 2000));
    const duration = Math.max(10, Math.min(1500, Number(item.duration) || 100));
    scheduleTone(frequency, 0, duration / 1000);
  }
}

async function processItems(items, replaying) {
  for (const item of items) {
    if (!item || typeof item !== "object") {
      continue;
    }
    if (item.op) {
      applyDrawOperation(item);
      continue;
    }
    switch (item.type) {
      case "screen":
        configureCanvas(
          item.width,
          item.height,
          item.panel_width,
          item.panel_height,
          item.bar,
          item.bar_size,
        );
        scheduleChromeUpdate();
        break;
      case "state":
        applyStateItem(item);
        break;
      case "log":
        appendLog(item.level || "info", item.text || "");
        break;
      case "error":
        appendLog("error", `${item.source || "app"}: ${item.text || "unknown error"}`);
        setErrorOverlay(`${item.source || "app"}: ${item.text || "unknown error"}`);
        break;
      case "toast":
        if (!replaying) {
          showToast(item.text || "");
          appendLog("info", `提示：${item.text || ""}`);
        }
        break;
      case "audio":
        if (!replaying) {
          handleAudio(item);
        }
        break;
      case "ui_input":
        if (!replaying) {
          enqueueInput(item.options);
        }
        break;
      case "exit":
        setExitOverlay(true);
        break;
      case "timer":
        uiState = normalizedState(
          { timer_ms: Number(item.ms) || 0 },
          uiState,
        );
        scheduleChromeUpdate();
        break;
      default:
        break;
    }
  }
}

function scheduleChromeUpdate() {
  if (uiUpdateQueued) {
    return;
  }
  uiUpdateQueued = true;
  requestAnimationFrame(() => {
    uiUpdateQueued = false;
    updateChrome();
  });
}

function updateChrome() {
  const landscape = panelWidth > panelHeight;
  const viewportSuffix =
    width === panelWidth && height === panelHeight
      ? ""
      : ` · UI ${width}×${height}`;
  dom.screenMeta.textContent = `${panelWidth} × ${panelHeight}${viewportSuffix} · ${landscape ? "横屏" : "竖屏"}`;
  dom.deviceScreen.classList.toggle("landscape", landscape);
  dom.systemBar.classList.toggle("landscape", landscape);
  dom.systemBar.classList.toggle("right", barSide === "right");
  dom.systemBar.classList.toggle("bottom", barSide === "bottom");
  dom.systemBar.classList.toggle(
    "hidden",
    uiState.keys_visible === false || barSide === "none",
  );
  const keys = Array.isArray(uiState.keys) ? uiState.keys : [null, null];
  const left = keys[0] == null || keys[0] === "" ? "左键" : String(keys[0]);
  const right = keys[1] == null || keys[1] === "" ? "右键" : String(keys[1]);
  dom.softLeft.textContent = left;
  dom.softRight.textContent = right;
  dom.softLeft.classList.toggle("empty", keys[0] == null || keys[0] === "");
  dom.softRight.classList.toggle("empty", keys[1] == null || keys[1] === "");

  dom.dragPill.textContent = uiState.drag_mode ? "拖拽模式" : "触摸模式";
  dom.dragPill.classList.toggle("active", uiState.drag_mode === true);
  dom.timerPill.textContent =
    uiState.timer_ms > 0 ? `定时器 ${uiState.timer_ms}ms` : "无定时器";
  dom.timerPill.classList.toggle("active", uiState.timer_ms > 0);

  dom.refreshInfo.textContent = lastRefresh
    ? `刷新: ${lastRefresh.mode} ${lastRefresh.w}×${lastRefresh.h} @ ${lastRefresh.x},${lastRefresh.y}`
    : "等待刷新";

  for (const button of dom.orientationGroup.querySelectorAll("button")) {
    const wanted = button.dataset.orientation;
    const active = wanted === (landscape ? "landscape" : "portrait");
    button.classList.toggle("active", active);
  }

  const point = pointerState ? pointerState.last : hoverPoint;
  dom.pointerCoords.textContent = point
    ? `x ${Math.round(point.x)} · y ${Math.round(point.y)}`
    : "x — · y —";
}

function updateAppChrome(app) {
  if (!app) {
    return;
  }
  currentApp = app;
  dom.appSelect.value = app.id;
  dom.appName.textContent = app.name || app.id;
  dom.appDescription.textContent =
    app.description || (app.author ? `作者：${app.author}` : "暂无描述");
  if (dom.downloadAppLink) {
    dom.downloadAppLink.href = `/api/download/${encodeURIComponent(app.id)}`;
    dom.downloadAppLink.download = `${app.id}.zip`;
    dom.downloadAppLink.title = `下载 ${app.name || app.id}（ZIP，解压到 /sdcard/apps/）`;
    dom.downloadAppLink.classList.remove("disabled");
    dom.downloadAppLink.removeAttribute("aria-disabled");
  }
  dom.appIcon.replaceChildren();
  if (app.has_icon) {
    const image = document.createElement("img");
    image.alt = "";
    image.src = `/api/icon/${encodeURIComponent(app.id)}?v=${Date.now()}`;
    image.addEventListener("error", () => {
      dom.appIcon.textContent = (app.name || app.id).slice(0, 3).toUpperCase();
    });
    dom.appIcon.append(image);
  } else {
    dom.appIcon.textContent = (app.name || app.id).slice(0, 3).toUpperCase();
  }
  if (app.manifest_error) {
    dom.manifestWarning.textContent = `manifest.json 解析失败：${app.manifest_error}`;
    dom.manifestWarning.classList.remove("hidden");
  } else {
    dom.manifestWarning.classList.add("hidden");
    dom.manifestWarning.textContent = "";
  }
}

function setSelectedApp(appId) {
  const app = apps.find((item) => item.id === appId);
  if (app) {
    updateAppChrome(app);
  }
}

function populateAppSelect() {
  dom.appSelect.replaceChildren();
  for (const app of apps) {
    const option = document.createElement("option");
    option.value = app.id;
    option.textContent = app.name || app.id;
    dom.appSelect.append(option);
  }
  if (currentApp && apps.some((app) => app.id === currentApp.id)) {
    dom.appSelect.value = currentApp.id;
  }
}

async function fetchJson(url, options = {}) {
  const response = await fetch(url, {
    cache: "no-store",
    ...options,
  });
  let payload = null;
  try {
    payload = await response.json();
  } catch {
    payload = null;
  }
  if (!response.ok) {
    const message =
      payload && payload.error
        ? payload.error
        : `请求失败（HTTP ${response.status}）`;
    throw new Error(message);
  }
  return payload;
}

async function loadApps(initial = false) {
  try {
    serverInfo = await fetchJson("/api/apps");
    apps = Array.isArray(serverInfo.apps) ? serverInfo.apps : [];
    autoReload = serverInfo.auto_reload !== false;
    dom.autoReloadToggle.checked = autoReload;
    dom.luaInfo.textContent = serverInfo.lua
      ? `Lua · ${serverInfo.lua}`
      : "Lua · 未知";
    if (serverInfo.active_app) {
      setSelectedApp(serverInfo.active_app);
    }
    populateAppSelect();
    if (apps.length === 0) {
      dom.appName.textContent = "没有应用";
      dom.appDescription.textContent =
        "在 apps/<app-id>/main.lua 添加应用后刷新列表。";
      dom.appSelect.disabled = true;
      return false;
    }
    dom.appSelect.disabled = false;
    if (initial) {
      dom.appDescription.textContent =
        "选择应用后会在本地 Lua 运行时中启动。";
    }
    return true;
  } catch (error) {
    setConnection("offline");
    appendLog("error", `读取应用列表失败：${error.message}`);
    return false;
  }
}

function queueSnapshot(data, options, epoch) {
  applyQueue = applyQueue
    .then(async () => {
      if (epoch !== stateEpoch) {
        return;
      }
      await applySnapshot(data, options);
    })
    .catch(async (error) => {
      appendLog("error", `应用回放失败：${error.message}`);
      setConnection("offline");
    });
  return applyQueue;
}

async function applySnapshot(data, options = {}) {
  if (!data || data.active === false) {
    setConnection("offline");
    return;
  }

  const reason = options.reason || "poll";
  const forceReset = options.forceReset === true;
  if (!forceReset && data.generation < generation) {
    return;
  }

  const isReset = forceReset || data.reset === true || data.generation !== generation;
  if (!isReset) {
    if (data.revision <= revision) {
      setConnection("online");
      return;
    }
    await processItems(data.items || [], false);
    revision = data.revision;
    uiState = normalizedState(data.state, uiState);
    if (data.last_error && !currentError) {
      setErrorOverlay(data.last_error);
    }
    setExitOverlay(data.exited === true);
    scheduleChromeUpdate();
    setConnection("online");
    return;
  }

  const autoDetected =
    generation >= 0 && data.generation > generation && reason === "poll";
  generation = data.generation;
  revision = data.revision;
  uiState = structuredClone(DEFAULT_STATE);
  currentError = null;
  setErrorOverlay(null);
  setExitOverlay(false);
  clearLog();
  const panelW = Number(data.panel_width) || 684;
  const panelH = Number(data.panel_height) || 1216;
  configureCanvas(
    data.width || panelW,
    data.height || panelH,
    panelW,
    panelH,
    data.state?.bar,
    data.state?.bar_size,
  );
  updateAppChrome(data.app || currentApp);
  if (data.app) {
    const index = apps.findIndex((app) => app.id === data.app.id);
    if (index >= 0) {
      apps[index] = { ...apps[index], ...data.app };
    } else {
      apps.push(data.app);
    }
    populateAppSelect();
  }

  await processItems(data.items || [], true);
  uiState = normalizedState(data.state, DEFAULT_STATE);
  if (data.last_error) {
    setErrorOverlay(data.last_error);
  }
  setExitOverlay(data.exited === true);
  scheduleChromeUpdate();
  setConnection("online");

  if (autoDetected) {
    appendLog("event", "检测到文件变化，已自动重载");
  } else if (reason === "launch") {
    appendLog("event", `已启动 ${data.app?.name || data.app?.id || "应用"}`);
  } else if (reason === "reload") {
    appendLog("event", "应用已重新加载");
  } else if (reason === "clear") {
    appendLog("event", "应用数据已清空并重新启动");
  } else if (reason === "relaunch") {
    appendLog("event", "应用已重新运行");
  }
}

function currentOrientationSize(explicitOrientation = null) {
  const orientation =
    explicitOrientation ||
    (panelWidth > panelHeight ? "landscape" : "portrait");
  return orientation === "landscape"
    ? { width: 1216, height: 684 }
    : { width: 684, height: 1216 };
}

async function launchApp(appId, orientation = null) {
  if (!appId) {
    return;
  }
  stateEpoch += 1;
  const epoch = stateEpoch;
  setConnection("connecting");
  const size = currentOrientationSize(orientation);
  try {
    const snapshot = await fetchJson("/api/launch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        app_id: appId,
        width: size.width,
        height: size.height,
      }),
    });
    saveString("lumi-sim-app", appId);
    saveString("lumi-sim-orientation", size.width > size.height ? "landscape" : "portrait");
    await queueSnapshot(snapshot, { reason: "launch", forceReset: true }, epoch);
    startPolling();
  } catch (error) {
    setConnection("offline");
    appendLog("error", `启动失败：${error.message}`);
    showToast(`启动失败：${error.message}`);
  }
}

async function reloadApp(reason = "reload") {
  if (!currentApp) {
    return;
  }
  stateEpoch += 1;
  const epoch = stateEpoch;
  setConnection("connecting");
  try {
    const snapshot = await fetchJson("/api/reload", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: "{}",
    });
    await queueSnapshot(snapshot, { reason, forceReset: true }, epoch);
  } catch (error) {
    setConnection("offline");
    appendLog("error", `重新加载失败：${error.message}`);
    showToast(`重新加载失败：${error.message}`);
  }
}

async function clearAppData() {
  if (!currentApp) {
    return;
  }
  if (!window.confirm(`清空 ${currentApp.name || currentApp.id} 的模拟器数据？`)) {
    return;
  }
  stateEpoch += 1;
  const epoch = stateEpoch;
  try {
    const snapshot = await fetchJson("/api/clear-data", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: "{}",
    });
    await queueSnapshot(snapshot, { reason: "clear", forceReset: true }, epoch);
  } catch (error) {
    appendLog("error", `清空数据失败：${error.message}`);
    showToast(`清空数据失败：${error.message}`);
  }
}

async function sendResize(orientation) {
  if (appExited) {
    await launchApp(currentApp?.id, orientation);
    return;
  }
  const size = currentOrientationSize(orientation);
  if (
    size.width === panelWidth &&
    size.height === panelHeight &&
    !appExited
  ) {
    return;
  }
  saveString("lumi-sim-orientation", orientation);
  enqueueEvent({
    cmd: "resize",
    width: size.width,
    height: size.height,
  });
  appendLog("event", `旋转屏幕：${size.width}×${size.height}`);
}

function enqueueEvent(event) {
  const epoch = stateEpoch;
  eventQueue = eventQueue
    .then(async () => {
      if (epoch !== stateEpoch) {
        return;
      }
      const payload = {
        event,
        since_generation: generation,
        since_revision: revision,
      };
      const snapshot = await fetchJson("/api/event", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      await queueSnapshot(snapshot, { reason: "event" }, epoch);
    })
    .catch((error) => {
      appendLog("error", `事件发送失败：${error.message}`);
      setConnection("retrying");
    });
  return eventQueue;
}

async function pollLoop() {
  while (pollRunning) {
    const epoch = stateEpoch;
    const controller = new AbortController();
    pollAbortController = controller;
    const params = new URLSearchParams({
      since_generation: String(generation),
      since_revision: String(revision),
      wait: "20",
    });
    try {
      const response = await fetch(`/api/state?${params.toString()}`, {
        cache: "no-store",
        signal: controller.signal,
      });
      if (!response.ok) {
        throw new Error(`HTTP ${response.status}`);
      }
      const snapshot = await response.json();
      if (epoch !== stateEpoch) {
        continue;
      }
      if (snapshot.active === false) {
        if (currentApp && apps.some((app) => app.id === currentApp.id)) {
          await launchApp(
            currentApp.id,
            panelWidth > panelHeight ? "landscape" : "portrait",
          );
        } else {
          await sleep(800);
        }
        continue;
      }
      await queueSnapshot(snapshot, { reason: "poll" }, epoch);
    } catch (error) {
      if (controller.signal.aborted) {
        continue;
      }
      setConnection("retrying");
      await sleep(900);
    }
  }
}

function startPolling() {
  if (pollRunning) {
    return;
  }
  pollRunning = true;
  pollLoop();
}

function stopPolling() {
  pollRunning = false;
  if (pollAbortController) {
    pollAbortController.abort();
    pollAbortController = null;
  }
}

function logicalPointFromEvent(event) {
  const rect = dom.displayCanvas.getBoundingClientRect();
  const x = ((event.clientX - rect.left) / Math.max(1, rect.width)) * width;
  const y = ((event.clientY - rect.top) / Math.max(1, rect.height)) * height;
  return {
    x: Math.max(0, Math.min(width - 1, x)),
    y: Math.max(0, Math.min(height - 1, y)),
  };
}

function distanceBetween(a, b) {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

function handlePointerDown(event) {
  if (event.pointerType === "mouse" && event.button !== 0) {
    return;
  }
  ensureAudio();
  const point = logicalPointFromEvent(event);
  pointerId = event.pointerId;
  pointerState = {
    start: point,
    last: point,
    moved: false,
    lastMoveSent: 0,
  };
  dom.displayCanvas.setPointerCapture(event.pointerId);
  hoverPoint = point;
  scheduleChromeUpdate();
  enqueueEvent({
    cmd: "touch",
    ev: "down",
    x: Math.round(point.x),
    y: Math.round(point.y),
  });
  event.preventDefault();
}

function handlePointerMove(event) {
  const point = logicalPointFromEvent(event);
  hoverPoint = point;
  if (!pointerState || event.pointerId !== pointerId) {
    scheduleChromeUpdate();
    return;
  }
  pointerState.last = point;
  if (distanceBetween(pointerState.start, point) > 5) {
    pointerState.moved = true;
  }
  if (
    uiState.drag_mode === true &&
    performance.now() - pointerState.lastMoveSent >= 16
  ) {
    pointerState.lastMoveSent = performance.now();
    enqueueEvent({
      cmd: "touch",
      ev: "move",
      x: Math.round(point.x),
      y: Math.round(point.y),
    });
  }
  scheduleChromeUpdate();
}

function finishPointer(event, cancelled) {
  if (!pointerState || event.pointerId !== pointerId) {
    return;
  }
  const active = pointerState;
  const point = cancelled ? active.last : logicalPointFromEvent(event);
  pointerState = null;
  pointerId = null;
  hoverPoint = point;
  scheduleChromeUpdate();

  enqueueEvent({
    cmd: "touch",
    ev: "up",
    x: Math.round(point.x),
    y: Math.round(point.y),
  });

  if (cancelled) {
    return;
  }

  const dx = point.x - active.start.x;
  const dy = point.y - active.start.y;
  const threshold = Math.max(36, Math.min(width, height) * 0.08);
  if (
    active.moved &&
    uiState.drag_mode !== true &&
    Math.max(Math.abs(dx), Math.abs(dy)) >= threshold
  ) {
    if (Math.abs(dx) >= Math.abs(dy)) {
      const fingerDirection = dx > 0 ? "右滑" : "左滑";
      const callbackValue = dx > 0 ? -1 : 1;
      enqueueEvent({ cmd: "swipe", dir: callbackValue });
      appendLog(
        "gesture",
        `${fingerDirection} → on_swipe(${callbackValue})`,
      );
    } else {
      const fingerDirection = dy > 0 ? "下滑" : "上滑";
      const callbackValue = dy > 0 ? 1 : -1;
      enqueueEvent({ cmd: "vswipe", dir: callbackValue });
      appendLog(
        "gesture",
        `${fingerDirection} → on_vswipe(${callbackValue})`,
      );
    }
  } else if (!active.moved) {
    appendLog(
      "event",
      `点击 (${Math.round(point.x)}, ${Math.round(point.y)})`,
    );
  }
}

function sendSoftKey(key, label) {
  if (appExited) {
    return;
  }
  appendLog("event", `${label} → on_key(${key})`);
  enqueueEvent({ cmd: "key", key });
}

function sendKeyboardGesture(key) {
  if (appExited || uiState.drag_mode) {
    return;
  }
  const mapping = {
    ArrowLeft: { cmd: "swipe", dir: 1, text: "← on_swipe(1)" },
    ArrowRight: { cmd: "swipe", dir: -1, text: "→ on_swipe(-1)" },
    ArrowUp: { cmd: "vswipe", dir: -1, text: "↑ on_vswipe(-1)" },
    ArrowDown: { cmd: "vswipe", dir: 1, text: "↓ on_vswipe(1)" },
  };
  const action = mapping[key];
  if (!action) {
    return;
  }
  appendLog("gesture", action.text);
  enqueueEvent({ cmd: action.cmd, dir: action.dir });
}

function toggleOrientation() {
  sendResize(panelWidth > panelHeight ? "portrait" : "landscape");
}

function bindEvents() {
  dom.appSelect.addEventListener("change", () => {
    const orientation = panelWidth > panelHeight ? "landscape" : "portrait";
    launchApp(dom.appSelect.value, orientation);
  });
  dom.refreshAppsBtn.addEventListener("click", async () => {
    const ok = await loadApps(false);
    if (ok) {
      showToast("应用列表已刷新");
    }
  });
  dom.reloadBtn.addEventListener("click", () => reloadApp("reload"));
  dom.clearDataBtn.addEventListener("click", clearAppData);
  dom.relaunchBtn.addEventListener("click", () => reloadApp("relaunch"));
  dom.orientationGroup.addEventListener("click", (event) => {
    const button = event.target.closest("button[data-orientation]");
    if (button) {
      sendResize(button.dataset.orientation);
    }
  });
  dom.autoReloadToggle.addEventListener("change", async () => {
    autoReload = dom.autoReloadToggle.checked;
    try {
      await fetchJson("/api/settings", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ auto_reload: autoReload }),
      });
      appendLog("info", autoReload ? "已开启自动重载" : "已关闭自动重载");
    } catch (error) {
      dom.autoReloadToggle.checked = !autoReload;
      autoReload = !autoReload;
      appendLog("error", `保存设置失败：${error.message}`);
    }
  });
  dom.refreshToggle.addEventListener("change", () => {
    showRefresh = dom.refreshToggle.checked;
    saveBoolean("lumi-sim-refresh", showRefresh);
    if (!showRefresh && refreshCtx) {
      refreshCtx.clearRect(0, 0, width, height);
      refreshRects = [];
    }
  });
  dom.soundToggle.addEventListener("change", () => {
    soundEnabled = dom.soundToggle.checked;
    saveBoolean("lumi-sim-sound", soundEnabled);
    if (!soundEnabled) {
      stopAudio();
    }
  });
  dom.clearLogBtn.addEventListener("click", clearLog);

  dom.softLeft.addEventListener("click", () => sendSoftKey(0, "左键"));
  dom.softRight.addEventListener("click", () => sendSoftKey(2, "右键"));
  dom.softHome.addEventListener("click", () => {
    if (!appExited) {
      appendLog("event", "首页 → 退出应用");
      enqueueEvent({ cmd: "exit" });
    }
  });

  dom.displayCanvas.addEventListener("pointerdown", handlePointerDown);
  dom.displayCanvas.addEventListener("pointermove", handlePointerMove);
  dom.displayCanvas.addEventListener("pointerup", (event) =>
    finishPointer(event, false),
  );
  dom.displayCanvas.addEventListener("pointercancel", (event) =>
    finishPointer(event, true),
  );
  dom.displayCanvas.addEventListener("pointerleave", () => {
    if (!pointerState) {
      hoverPoint = null;
      scheduleChromeUpdate();
    }
  });

  dom.inputForm.addEventListener("submit", (event) => {
    event.preventDefault();
    finishInput(true);
  });
  dom.inputCancel.addEventListener("click", () => finishInput(false));
  dom.inputModal.addEventListener("pointerdown", (event) => {
    if (event.target === dom.inputModal) {
      finishInput(false);
    }
  });

  window.addEventListener("keydown", (event) => {
    const target = event.target;
    const typing =
      target instanceof HTMLInputElement ||
      target instanceof HTMLSelectElement ||
      target instanceof HTMLTextAreaElement;
    if (!dom.inputModal.classList.contains("hidden") && event.key === "Escape") {
      event.preventDefault();
      finishInput(false);
      return;
    }
    if (typing) {
      return;
    }
    if (!dom.inputModal.classList.contains("hidden")) {
      return;
    }
    if (event.metaKey || event.ctrlKey || event.altKey) {
      return;
    }
    if (
      event.key === "ArrowUp" ||
      event.key === "ArrowDown" ||
      event.key === "ArrowLeft" ||
      event.key === "ArrowRight"
    ) {
      event.preventDefault();
      sendKeyboardGesture(event.key);
    } else if (event.key === "[") {
      sendSoftKey(0, "左键");
    } else if (event.key === "]") {
      sendSoftKey(2, "右键");
    } else if (event.key.toLowerCase() === "o") {
      toggleOrientation();
    } else if (event.key.toLowerCase() === "r") {
      reloadApp("reload");
    }
  });

  const resizeObserver = new ResizeObserver(() => updateScale());
  resizeObserver.observe(dom.deviceWrap);
  window.addEventListener("resize", updateScale);
  document.addEventListener(
    "pointerdown",
    () => {
      ensureAudio();
    },
    { once: true },
  );
}

async function initialize() {
  cacheDom();
  soundEnabled = loadBoolean("lumi-sim-sound", true);
  showRefresh = loadBoolean("lumi-sim-refresh", true);
  dom.soundToggle.checked = soundEnabled;
  dom.refreshToggle.checked = showRefresh;
  configureCanvas(684, 1216, 684, 1216, "bottom", 34);
  bindEvents();
  updateChrome();

  const hasApps = await loadApps(true);
  if (!hasApps) {
    return;
  }

  const query = new URLSearchParams(window.location.search);
  const requestedApp = query.get("app");
  const serverActive = serverInfo.active_app;

  if (serverActive && apps.some((app) => app.id === serverActive)) {
    stateEpoch += 1;
    const epoch = stateEpoch;
    try {
      const snapshot = await fetchJson(
        "/api/state?since_generation=-1&since_revision=-1&wait=0",
      );
      if (snapshot.active === false) {
        const preferred = apps.some((app) => app.id === requestedApp)
          ? requestedApp
          : apps[0].id;
        await launchApp(preferred, loadString("lumi-sim-orientation", "portrait"));
      } else {
        await queueSnapshot(snapshot, { reason: "launch", forceReset: true }, epoch);
        startPolling();
      }
    } catch (error) {
      appendLog("error", `恢复会话失败：${error.message}`);
    }
    return;
  }

  const preferred = apps.some((app) => app.id === requestedApp)
    ? requestedApp
    : apps.some((app) => app.id === loadString("lumi-sim-app", ""))
      ? loadString("lumi-sim-app", "")
      : apps[0].id;
  await launchApp(preferred, loadString("lumi-sim-orientation", "portrait"));
}

window.addEventListener("DOMContentLoaded", initialize);
window.addEventListener("beforeunload", () => {
  stopPolling();
});
