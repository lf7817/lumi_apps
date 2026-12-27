import "./simulator.css";
import "./web.css";
import { apps as bundledApps } from "virtual:lumi-apps";
import { AudioController } from "./audio";
import { parseDapPackage, type ParsedDapPackage } from "./dap-package";
import {
  defaultUiState,
  type BundledApp,
  type LocalDapSource,
  type LuaItem,
  type SimCommand,
  type SimSnapshot,
  type SimUiState,
} from "./protocol";
import { CanvasRenderer } from "./renderer";
import { SimulatorClient } from "./simulator-client";

function element<T extends HTMLElement>(id: string): T {
  const found = document.getElementById(id);
  if (!found) {
    throw new Error(`Missing required element #${id}`);
  }
  return found as T;
}

const dom = {
  appSelect: element<HTMLSelectElement>("appSelect"),
  appIcon: element<HTMLDivElement>("appIcon"),
  appName: element<HTMLDivElement>("appName"),
  appOrigin: element<HTMLSpanElement>("appOrigin"),
  appDescription: element<HTMLDivElement>("appDescription"),
  manifestWarning: element<HTMLDivElement>("manifestWarning"),
  downloadAppLink: element<HTMLAnchorElement>("downloadAppLink"),
  openDapBtn: element<HTMLButtonElement>("openDapBtn"),
  dapFileInput: element<HTMLInputElement>("dapFileInput"),
  dapDropOverlay: element<HTMLDivElement>("dapDropOverlay"),
  refreshAppsBtn: element<HTMLButtonElement>("refreshAppsBtn"),
  orientationGroup: element<HTMLDivElement>("orientationGroup"),
  reloadBtn: element<HTMLButtonElement>("reloadBtn"),
  clearDataBtn: element<HTMLButtonElement>("clearDataBtn"),
  refreshToggle: element<HTMLInputElement>("refreshToggle"),
  soundToggle: element<HTMLInputElement>("soundToggle"),
  wifiToggle: element<HTMLInputElement>("wifiToggle"),
  clearLogBtn: element<HTMLButtonElement>("clearLogBtn"),
  logList: element<HTMLDivElement>("logList"),
  luaInfo: element<HTMLSpanElement>("luaInfo"),
  connectionDot: element<HTMLSpanElement>("connectionDot"),
  stage: element<HTMLElement>("stage"),
  deviceWrap: element<HTMLDivElement>("deviceWrap"),
  deviceScreen: element<HTMLDivElement>("deviceScreen"),
  displayCanvas: element<HTMLCanvasElement>("displayCanvas"),
  refreshCanvas: element<HTMLCanvasElement>("refreshCanvas"),
  errorOverlay: element<HTMLDivElement>("errorOverlay"),
  exitOverlay: element<HTMLDivElement>("exitOverlay"),
  relaunchBtn: element<HTMLButtonElement>("relaunchBtn"),
  systemBar: element<HTMLDivElement>("systemBar"),
  softLeft: element<HTMLButtonElement>("softLeft"),
  softHome: element<HTMLButtonElement>("softHome"),
  softRight: element<HTMLButtonElement>("softRight"),
  screenMeta: element<HTMLSpanElement>("screenMeta"),
  dragPill: element<HTMLSpanElement>("dragPill"),
  timerPill: element<HTMLSpanElement>("timerPill"),
  wifiPill: element<HTMLSpanElement>("wifiPill"),
  pointerCoords: element<HTMLSpanElement>("pointerCoords"),
  refreshInfo: element<HTMLSpanElement>("refreshInfo"),
  toast: element<HTMLDivElement>("toast"),
  inputModal: element<HTMLDivElement>("inputModal"),
  inputForm: element<HTMLFormElement>("inputForm"),
  inputTitle: element<HTMLHeadingElement>("inputTitle"),
  inputField: element<HTMLInputElement>("inputField"),
  inputCancel: element<HTMLButtonElement>("inputCancel"),
};

interface InputOptions {
  title: string;
  value: string;
  placeholder: string;
  maxLength: number;
  password: boolean;
}

interface PointerState {
  start: { x: number; y: number };
  last: { x: number; y: number };
  moved: boolean;
  lastMoveSent: number;
}

interface SnapshotOptions {
  reason?: "launch" | "reload" | "clear" | "relaunch" | "event";
  reset?: boolean;
}

let apps: BundledApp[] = [...bundledApps];
const localDapSources = new Map<string, LocalDapSource>();
let currentApp: BundledApp | null = null;
let uiState: SimUiState = defaultUiState();
let generation = -1;
let stateEpoch = 0;
let currentError: string | null = null;
let appExited = false;
let soundEnabled = true;
let showRefresh = true;
let wifiEnabled = true;
let eventQueue: Promise<void> = Promise.resolve();
let inputQueue: InputOptions[] = [];
let activeInput: InputOptions | null = null;
let pointerState: PointerState | null = null;
let activePointerId: number | null = null;
let hoverPoint: { x: number; y: number } | null = null;
let toastTimer: ReturnType<typeof setTimeout> | null = null;
let uiUpdateQueued = false;
let sessionId = "";
let client: SimulatorClient;
let renderer: CanvasRenderer;
const audio = new AudioController();

function loadBoolean(key: string, fallback: boolean): boolean {
  try {
    const value = localStorage.getItem(key);
    return value === null ? fallback : value === "1";
  } catch {
    return fallback;
  }
}

function saveBoolean(key: string, value: boolean): void {
  try {
    localStorage.setItem(key, value ? "1" : "0");
  } catch {
    // localStorage may be disabled in restricted browser modes.
  }
}

function loadString(key: string, fallback: string): string {
  try {
    return localStorage.getItem(key) || fallback;
  } catch {
    return fallback;
  }
}

function saveString(key: string, value: string): void {
  try {
    localStorage.setItem(key, value);
  } catch {
    // Ignore storage errors.
  }
}

function formatTime(date = new Date()): string {
  return [date.getHours(), date.getMinutes(), date.getSeconds()]
    .map((part) => String(part).padStart(2, "0"))
    .join(":");
}

function appendLog(level: string, text: string): void {
  const entry = document.createElement("div");
  entry.className = `log-entry log-${level}`;
  const time = document.createElement("span");
  time.className = "log-time";
  time.textContent = formatTime();
  const message = document.createElement("span");
  message.className = "log-message";
  message.textContent = text;
  entry.append(time, message);
  dom.logList.append(entry);
  while (dom.logList.childElementCount > 400) {
    dom.logList.firstElementChild?.remove();
  }
  dom.logList.scrollTop = dom.logList.scrollHeight;
}

function clearLog(): void {
  dom.logList.replaceChildren();
}

function setConnection(status: "online" | "connecting" | "retrying" | "offline"): void {
  dom.connectionDot.className = `status-dot ${status}`;
  const labels: Record<string, string> = {
    online: "Lua 运行中（当前标签页独立会话）",
    connecting: "正在准备 Lua 运行时",
    retrying: "正在重试",
    offline: "模拟器不可用",
  };
  dom.connectionDot.title = labels[status] ?? status;
}

function showToast(text: string): void {
  if (toastTimer !== null) {
    clearTimeout(toastTimer);
  }
  dom.toast.textContent = text;
  dom.toast.classList.remove("hidden");
  toastTimer = setTimeout(() => {
    dom.toast.classList.add("hidden");
    toastTimer = null;
  }, 2400);
}

function normalizedState(raw: any, fallback = uiState): SimUiState {
  const source = raw && typeof raw === "object" ? raw : {};
  const next = {
    ...fallback,
    ...source,
  } as SimUiState;
  const keys = Array.isArray(source.keys)
    ? source.keys
    : Array.isArray(next.keys)
      ? next.keys
      : [null, null];
  next.keys = [keys[0] ?? null, keys[1] ?? null];
  next.keys_visible = next.keys_visible !== false;
  next.drag_mode = next.drag_mode === true;
  next.keep_awake = next.keep_awake !== false;
  next.dark = next.dark === true;
  next.timer_ms = Math.max(0, Number(next.timer_ms) || 0);
  next.width = Math.max(1, Number(next.width) || fallback.width);
  next.height = Math.max(1, Number(next.height) || fallback.height);
  next.panel_width = Math.max(
    next.width,
    Number(next.panel_width) || fallback.panel_width,
  );
  next.panel_height = Math.max(
    next.height,
    Number(next.panel_height) || fallback.panel_height,
  );
  next.bar =
    next.bar === "none" || next.bar === "right" || next.bar === "bottom"
      ? next.bar
      : fallback.bar;
  next.bar_size = Math.max(0, Number(next.bar_size) || 0);
  return next;
}

function updateAppChrome(app: BundledApp | null): void {
  if (!app) {
    return;
  }
  currentApp = app;
  dom.appSelect.value = app.key;
  dom.appName.textContent = app.name || app.id;
  dom.appOrigin.textContent = app.origin === "dap" ? "DAP 包" : "源码";
  dom.appOrigin.classList.toggle("dap", app.origin === "dap");
  dom.appOrigin.classList.remove("hidden");
  dom.appDescription.textContent =
    app.description || (app.author ? `作者：${app.author}` : "暂无描述");
  if (app.origin === "dap") {
    dom.downloadAppLink.removeAttribute("href");
    dom.downloadAppLink.classList.add("disabled");
    dom.downloadAppLink.setAttribute("aria-disabled", "true");
    dom.downloadAppLink.title = "本地 DAP 包已直接用于模拟器预览";
  } else {
    const downloadUrl = new URL(
      `./downloads/${encodeURIComponent(app.id)}.dap`,
      window.location.href,
    );
    dom.downloadAppLink.href = downloadUrl.href;
    dom.downloadAppLink.download = `${app.id}.dap`;
    dom.downloadAppLink.title = `下载 ${app.name || app.id}（DAP，复制到 /sdcard/apps/）`;
    dom.downloadAppLink.classList.remove("disabled");
    dom.downloadAppLink.removeAttribute("aria-disabled");
  }
  dom.appIcon.replaceChildren();
  if (app.hasIcon && app.iconDataUrl) {
    const image = document.createElement("img");
    image.alt = "";
    image.src = app.iconDataUrl;
    image.addEventListener("error", () => {
      dom.appIcon.textContent = (app.name || app.id)
        .slice(0, 3)
        .toUpperCase();
    });
    dom.appIcon.append(image);
  } else {
    dom.appIcon.textContent = (app.name || app.id).slice(0, 3).toUpperCase();
  }
  if (app.manifestError) {
    dom.manifestWarning.textContent = `manifest.json 解析失败：${app.manifestError}`;
    dom.manifestWarning.classList.remove("hidden");
  } else {
    dom.manifestWarning.classList.add("hidden");
    dom.manifestWarning.textContent = "";
  }
}

function populateAppSelect(): void {
  dom.appSelect.replaceChildren();
  for (const app of apps) {
    const option = document.createElement("option");
    option.value = app.key;
    option.textContent =
      app.origin === "dap"
        ? `${app.name || app.id} · DAP`
        : app.name || app.id;
    dom.appSelect.append(option);
  }
  if (currentApp && apps.some((app) => app.key === currentApp?.key)) {
    dom.appSelect.value = currentApp.key;
  }
}

function loadApps(): boolean {
  apps = [...bundledApps];
  populateAppSelect();
  if (apps.length === 0) {
    dom.appName.textContent = "没有应用";
    dom.appDescription.textContent =
      "在 apps/<app-id>/payload/main.lua 添加应用后重新构建模拟器。";
    dom.appSelect.disabled = true;
    return false;
  }
  dom.appSelect.disabled = false;
  return true;
}

function scheduleChromeUpdate(): void {
  if (uiUpdateQueued) {
    return;
  }
  uiUpdateQueued = true;
  requestAnimationFrame(() => {
    uiUpdateQueued = false;
    updateChrome();
  });
}

function updateChrome(): void {
  const landscape = renderer.panelWidth > renderer.panelHeight;
  const viewportSuffix =
    renderer.width === renderer.panelWidth &&
    renderer.height === renderer.panelHeight
      ? ""
      : ` · UI ${renderer.width}×${renderer.height}`;
  dom.screenMeta.textContent = `${renderer.panelWidth} × ${renderer.panelHeight}${viewportSuffix} · ${landscape ? "横屏" : "竖屏"}`;
  dom.deviceScreen.classList.toggle("landscape", landscape);
  dom.systemBar.classList.toggle("landscape", landscape);
  dom.systemBar.classList.toggle("right", renderer.barSide === "right");
  dom.systemBar.classList.toggle("bottom", renderer.barSide === "bottom");
  dom.systemBar.classList.toggle(
    "hidden",
    uiState.keys_visible === false || renderer.barSide === "none",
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
  dom.wifiPill.textContent = wifiEnabled ? "Wi-Fi 已连接" : "Wi-Fi 离线";
  dom.wifiPill.classList.toggle("active", wifiEnabled);
  dom.timerPill.textContent =
    uiState.timer_ms > 0 ? `定时器 ${uiState.timer_ms}ms` : "无定时器";
  dom.timerPill.classList.toggle("active", uiState.timer_ms > 0);

  const refresh = renderer.refreshState;
  dom.refreshInfo.textContent = refresh
    ? `刷新: ${refresh.mode} ${refresh.w}×${refresh.h} @ ${refresh.x},${refresh.y}`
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

function setErrorOverlay(message: string | null): void {
  currentError = message || null;
  if (!currentError) {
    dom.errorOverlay.classList.add("hidden");
    dom.errorOverlay.textContent = "";
    return;
  }
  dom.errorOverlay.textContent = `运行错误：${String(currentError).split("\n")[0]}`;
  dom.errorOverlay.classList.remove("hidden");
}

function setExitOverlay(exited: boolean): void {
  appExited = exited;
  dom.exitOverlay.classList.toggle("hidden", !exited);
}

function normalizeInputOptions(options: unknown): InputOptions {
  const value =
    options && typeof options === "object"
      ? (options as Record<string, unknown>)
      : {};
  return {
    title: String(value.title || "输入"),
    value: String(value.value ?? ""),
    placeholder: String(value.placeholder || ""),
    maxLength: Math.max(0, Number(value.max_len) || 0),
    password: value.password === true,
  };
}

function showNextInput(): void {
  if (activeInput || inputQueue.length === 0) {
    return;
  }
  activeInput = inputQueue.shift() ?? null;
  if (!activeInput) {
    return;
  }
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

function enqueueInput(options: unknown): void {
  inputQueue.push(normalizeInputOptions(options));
  showNextInput();
}

function cancelActiveInputs(): void {
  activeInput = null;
  inputQueue = [];
  dom.inputModal.classList.add("hidden");
}

function finishInput(ok: boolean): void {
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

function processItems(items: LuaItem[], replaying: boolean): void {
  for (const item of items) {
    if (!item || typeof item !== "object") {
      continue;
    }
    if (item.op) {
      renderer.apply(item);
      continue;
    }
    switch (item.type) {
      case "screen":
        renderer.configure(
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
        uiState = normalizedState(item, uiState);
        scheduleChromeUpdate();
        break;
      case "log":
        appendLog(String(item.level || "info"), String(item.text || ""));
        break;
      case "error": {
        const message = `${item.source || "app"}: ${item.text || "unknown error"}`;
        appendLog("error", message);
        setErrorOverlay(message);
        break;
      }
      case "toast":
        if (!replaying) {
          showToast(String(item.text || ""));
          appendLog("info", `提示：${item.text || ""}`);
        }
        break;
      case "audio":
        if (!replaying) {
          audio.handle(item);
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

function applySnapshot(
  snapshot: SimSnapshot,
  options: SnapshotOptions = {},
): void {
  const reset =
    options.reset === true || snapshot.generation !== generation;
  if (reset) {
    generation = snapshot.generation;
    currentError = null;
    setErrorOverlay(null);
    setExitOverlay(false);
    cancelActiveInputs();
    audio.stop();
    clearLog();
    uiState = normalizedState(snapshot.state, defaultUiState());
    const app = apps.find((candidate) => candidate.key === snapshot.appId);
    if (app) {
      updateAppChrome(app);
    }
    renderer.configure(
      snapshot.state.width,
      snapshot.state.height,
      snapshot.state.panel_width,
      snapshot.state.panel_height,
      snapshot.state.bar,
      snapshot.state.bar_size,
    );
    processItems(snapshot.items, true);
    uiState = normalizedState(snapshot.state, uiState);
    if (snapshot.lastError) {
      setErrorOverlay(snapshot.lastError);
    }
    setExitOverlay(snapshot.exited);
    scheduleChromeUpdate();
    const reason = options.reason || "launch";
    if (reason === "launch") {
      const previewLabel =
        currentApp?.origin === "dap"
          ? `DAP 包预览${currentApp.fileName ? `：${currentApp.fileName}` : ""}`
          : "源码预览";
      appendLog(
        "event",
        `已启动 ${currentApp?.name || snapshot.appId}（${previewLabel} · 浏览器内 Lua 5.4 · 当前标签页独立会话）`,
      );
    } else if (reason === "reload") {
      appendLog("event", "应用已重新加载");
    } else if (reason === "clear") {
      appendLog("event", "应用数据已清空并重新启动");
    } else if (reason === "relaunch") {
      appendLog("event", "应用已重新运行");
    }
  } else {
    processItems(snapshot.items, false);
    uiState = normalizedState(snapshot.state, uiState);
    if (snapshot.lastError && !currentError) {
      setErrorOverlay(snapshot.lastError);
    }
    setExitOverlay(snapshot.exited);
    scheduleChromeUpdate();
  }
  setConnection("online");
}

function currentOrientationSize(
  explicitOrientation: string | null = null,
): { width: number; height: number } {
  const orientation =
    explicitOrientation ||
    (renderer.panelWidth > renderer.panelHeight ? "landscape" : "portrait");
  return orientation === "landscape"
    ? { width: 1216, height: 684 }
    : { width: 684, height: 1216 };
}

async function launchApp(
  appKey: string,
  orientation: string | null = null,
): Promise<void> {
  const app = apps.find((candidate) => candidate.key === appKey);
  if (!app) {
    return;
  }
  stateEpoch += 1;
  const epoch = stateEpoch;
  updateAppChrome(app);
  setConnection("connecting");
  const size = currentOrientationSize(orientation);
  try {
    const localApp =
      app.origin === "dap" ? localDapSources.get(app.key) : undefined;
    const snapshot = await client.launch(
      app.key,
      size.width,
      size.height,
      sessionId,
      localApp,
      wifiEnabled,
    );
    if (epoch !== stateEpoch) {
      return;
    }
    if (app.origin === "source") {
      saveString("lumi-sim-app", app.key);
    }
    saveString(
      "lumi-sim-orientation",
      size.width > size.height ? "landscape" : "portrait",
    );
    applySnapshot(snapshot, { reason: "launch", reset: true });
  } catch (error) {
    if (epoch !== stateEpoch) {
      return;
    }
    setConnection("offline");
    const message = error instanceof Error ? error.message : String(error);
    appendLog("error", `启动失败：${message}`);
    showToast(`启动失败：${message}`);
  }
}

function addLocalDapApp(pkg: ParsedDapPackage): BundledApp {
  const key = `dap:${pkg.appId}`;
  localDapSources.set(key, {
    id: pkg.appId,
    name: pkg.name,
    main: pkg.main,
    version: pkg.version,
    capabilities: pkg.capabilities,
  });
  const app: BundledApp = {
    id: pkg.appId,
    key,
    origin: "dap",
    name: pkg.name,
    author: "",
    description: `本地 DAP 包：${pkg.fileName} · v${pkg.version}`,
    hasIcon: pkg.iconDataUrl !== null,
    iconDataUrl: pkg.iconDataUrl,
    manifestError: null,
    version: pkg.version,
    fileName: pkg.fileName,
  };
  const index = apps.findIndex((candidate) => candidate.key === key);
  if (index >= 0) {
    apps[index] = app;
  } else {
    apps.push(app);
  }
  populateAppSelect();
  dom.appSelect.value = key;
  return app;
}

async function loadDapFile(file: File): Promise<void> {
  if (!file.name.toLowerCase().endsWith(".dap")) {
    const message = `请选择 .dap 文件（收到 ${file.name}）`;
    appendLog("error", `DAP 预览失败：${message}`);
    showToast(`DAP 预览失败：${message}`);
    return;
  }
  try {
    const bytes = new Uint8Array(await file.arrayBuffer());
    const pkg = await parseDapPackage(bytes, file.name);
    const app = addLocalDapApp(pkg);
    appendLog(
      "info",
      `已载入 DAP 包：${file.name}（appId=${pkg.appId}，v${pkg.version}）`,
    );
    const orientation =
      renderer.panelWidth > renderer.panelHeight ? "landscape" : "portrait";
    await launchApp(app.key, orientation);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    appendLog("error", `DAP 预览失败：${message}`);
    showToast(`DAP 预览失败：${message}`);
  }
}

async function reloadApp(
  reason: "reload" | "relaunch" = "reload",
): Promise<void> {
  if (!currentApp) {
    return;
  }
  stateEpoch += 1;
  const epoch = stateEpoch;
  setConnection("connecting");
  try {
    const snapshot = await client.reload();
    if (epoch !== stateEpoch) {
      return;
    }
    applySnapshot(snapshot, { reason, reset: true });
  } catch (error) {
    if (epoch !== stateEpoch) {
      return;
    }
    setConnection("offline");
    const message = error instanceof Error ? error.message : String(error);
    appendLog("error", `重新加载失败：${message}`);
    showToast(`重新加载失败：${message}`);
  }
}

async function clearAppData(): Promise<void> {
  if (!currentApp) {
    return;
  }
  if (
    !window.confirm(`清空 ${currentApp.name || currentApp.id} 的当前标签页存档？`)
  ) {
    return;
  }
  stateEpoch += 1;
  const epoch = stateEpoch;
  setConnection("connecting");
  try {
    const snapshot = await client.clearData();
    if (epoch !== stateEpoch) {
      return;
    }
    applySnapshot(snapshot, { reason: "clear", reset: true });
  } catch (error) {
    if (epoch !== stateEpoch) {
      return;
    }
    setConnection("offline");
    const message = error instanceof Error ? error.message : String(error);
    appendLog("error", `清空数据失败：${message}`);
    showToast(`清空数据失败：${message}`);
  }
}

function enqueueEvent(command: SimCommand): Promise<void> {
  const epoch = stateEpoch;
  eventQueue = eventQueue
    .then(async () => {
      if (epoch !== stateEpoch) {
        return;
      }
      const snapshot = await client.command(command);
      if (epoch !== stateEpoch) {
        return;
      }
      applySnapshot(snapshot, { reason: "event" });
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      appendLog("error", `事件发送失败：${message}`);
      setConnection("offline");
    });
  return eventQueue;
}

function sendResize(orientation: string): void {
  if (appExited) {
    void launchApp(currentApp?.key ?? "", orientation);
    return;
  }
  const size = currentOrientationSize(orientation);
  if (
    size.width === renderer.panelWidth &&
    size.height === renderer.panelHeight &&
    !appExited
  ) {
    return;
  }
  saveString("lumi-sim-orientation", orientation);
  void enqueueEvent({
    cmd: "resize",
    width: size.width,
    height: size.height,
  });
  appendLog("event", `旋转屏幕：${size.width}×${size.height}`);
}

function distanceBetween(
  left: { x: number; y: number },
  right: { x: number; y: number },
): number {
  return Math.hypot(left.x - right.x, left.y - right.y);
}

function focusPlayArea(): void {
  dom.displayCanvas.focus({ preventScroll: true });
}

function handlePointerDown(event: PointerEvent): void {
  if (event.pointerType === "mouse" && event.button !== 0) {
    return;
  }
  audio.resume();
  focusPlayArea();
  const point = renderer.logicalPoint(event.clientX, event.clientY);
  activePointerId = event.pointerId;
  pointerState = {
    start: point,
    last: point,
    moved: false,
    lastMoveSent: 0,
  };
  dom.displayCanvas.setPointerCapture(event.pointerId);
  hoverPoint = point;
  scheduleChromeUpdate();
  void enqueueEvent({
    cmd: "touch",
    ev: "down",
    x: Math.round(point.x),
    y: Math.round(point.y),
  });
  event.preventDefault();
}

function handlePointerMove(event: PointerEvent): void {
  const point = renderer.logicalPoint(event.clientX, event.clientY);
  hoverPoint = point;
  if (!pointerState || event.pointerId !== activePointerId) {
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
    void enqueueEvent({
      cmd: "touch",
      ev: "move",
      x: Math.round(point.x),
      y: Math.round(point.y),
    });
  }
  scheduleChromeUpdate();
}

function finishPointer(event: PointerEvent, cancelled: boolean): void {
  if (!pointerState || event.pointerId !== activePointerId) {
    return;
  }
  const active = pointerState;
  const point = cancelled
    ? active.last
    : renderer.logicalPoint(event.clientX, event.clientY);
  pointerState = null;
  activePointerId = null;
  hoverPoint = point;
  scheduleChromeUpdate();

  void enqueueEvent({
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
  const threshold = Math.max(
    36,
    Math.min(renderer.width, renderer.height) * 0.08,
  );
  if (
    active.moved &&
    uiState.drag_mode !== true &&
    Math.max(Math.abs(dx), Math.abs(dy)) >= threshold
  ) {
    if (Math.abs(dx) >= Math.abs(dy)) {
      const fingerDirection = dx > 0 ? "右滑" : "左滑";
      const callbackValue = dx > 0 ? -1 : 1;
      void enqueueEvent({ cmd: "swipe", dir: callbackValue });
      appendLog("gesture", `${fingerDirection} → on_swipe(${callbackValue})`);
    } else {
      const fingerDirection = dy > 0 ? "下滑" : "上滑";
      const callbackValue = dy > 0 ? 1 : -1;
      void enqueueEvent({ cmd: "vswipe", dir: callbackValue });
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

function sendSoftKey(key: number, label: string): void {
  if (appExited) {
    return;
  }
  appendLog("event", `${label} → on_key(${key})`);
  void enqueueEvent({ cmd: "key", key });
}

function sendKeyboardGesture(key: string): void {
  if (appExited || uiState.drag_mode) {
    return;
  }
  const mapping: Record<
    string,
    { command: SimCommand; text: string }
  > = {
    ArrowLeft: {
      command: { cmd: "swipe", dir: 1 },
      text: "← on_swipe(1)",
    },
    ArrowRight: {
      command: { cmd: "swipe", dir: -1 },
      text: "→ on_swipe(-1)",
    },
    ArrowUp: {
      command: { cmd: "vswipe", dir: -1 },
      text: "↑ on_vswipe(-1)",
    },
    ArrowDown: {
      command: { cmd: "vswipe", dir: 1 },
      text: "↓ on_vswipe(1)",
    },
  };
  const action = mapping[key];
  if (!action) {
    return;
  }
  appendLog("gesture", action.text);
  void enqueueEvent(action.command);
}

function toggleOrientation(): void {
  sendResize(
    renderer.panelWidth > renderer.panelHeight ? "portrait" : "landscape",
  );
}

function resolveSessionId(): string {
  const prefix = "lumi-sim-web-session:";
  try {
    if (window.name.startsWith(prefix)) {
      const existing = window.name.slice(prefix.length);
      if (existing) {
        return existing;
      }
    }
    const id =
      typeof crypto.randomUUID === "function"
        ? crypto.randomUUID()
        : `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`;
    window.name = `${prefix}${id}`;
    return id;
  } catch {
    return `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`;
  }
}

function bindEvents(): void {
  dom.appSelect.addEventListener("change", () => {
    const appKey = dom.appSelect.value;
    focusPlayArea();
    const orientation =
      renderer.panelWidth > renderer.panelHeight ? "landscape" : "portrait";
    void launchApp(appKey, orientation);
  });
  dom.openDapBtn.addEventListener("click", () => {
    dom.dapFileInput.click();
  });
  dom.dapFileInput.addEventListener("change", () => {
    const file = dom.dapFileInput.files?.[0];
    dom.dapFileInput.value = "";
    if (file) {
      void loadDapFile(file);
    }
  });
  dom.refreshAppsBtn.addEventListener("click", () => {
    populateAppSelect();
    showToast("应用已随构建打包；更新 apps/ 后需重新构建或部署");
  });
  dom.reloadBtn.addEventListener("click", () => {
    void reloadApp("reload");
  });
  dom.clearDataBtn.addEventListener("click", () => {
    void clearAppData();
  });
  dom.relaunchBtn.addEventListener("click", () => {
    void reloadApp("relaunch");
  });
  dom.orientationGroup.addEventListener("click", (event) => {
    const target = event.target as HTMLElement | null;
    const button = target?.closest<HTMLButtonElement>(
      "button[data-orientation]",
    );
    if (button?.dataset.orientation) {
      sendResize(button.dataset.orientation);
    }
  });
  dom.refreshToggle.addEventListener("change", () => {
    showRefresh = dom.refreshToggle.checked;
    saveBoolean("lumi-sim-refresh", showRefresh);
    renderer.setShowRefresh(showRefresh);
  });
  dom.soundToggle.addEventListener("change", () => {
    soundEnabled = dom.soundToggle.checked;
    saveBoolean("lumi-sim-sound", soundEnabled);
    audio.setEnabled(soundEnabled);
  });
  dom.wifiToggle.addEventListener("change", () => {
    wifiEnabled = dom.wifiToggle.checked;
    saveBoolean("lumi-sim-wifi", wifiEnabled);
    updateChrome();
    appendLog("event", `模拟 Wi-Fi：${wifiEnabled ? "已连接" : "离线"}`);
    if (currentApp) {
      void client
        .setWifi(wifiEnabled)
        .then((snapshot) => {
          if (
            currentApp &&
            snapshot.appId === currentApp.key &&
            snapshot.generation >= generation
          ) {
            applySnapshot(snapshot, { reason: "event" });
          }
        })
        .catch((error: unknown) => {
          const message =
            error instanceof Error ? error.message : String(error);
          appendLog("error", `切换模拟 Wi-Fi 失败：${message}`);
        });
    }
  });
  dom.clearLogBtn.addEventListener("click", clearLog);

  dom.softLeft.addEventListener("click", () => sendSoftKey(0, "左键"));
  dom.softRight.addEventListener("click", () => sendSoftKey(2, "右键"));
  dom.softHome.addEventListener("click", () => {
    if (!appExited) {
      appendLog("event", "首页 → 退出应用");
      void enqueueEvent({ cmd: "exit" });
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

  let dragDepth = 0;
  const hasFiles = (event: DragEvent): boolean =>
    Array.from(event.dataTransfer?.types ?? []).includes("Files");
  window.addEventListener("dragenter", (event) => {
    if (!hasFiles(event)) {
      return;
    }
    event.preventDefault();
    dragDepth += 1;
    dom.dapDropOverlay.classList.remove("hidden");
  });
  window.addEventListener("dragover", (event) => {
    if (!hasFiles(event)) {
      return;
    }
    event.preventDefault();
    if (event.dataTransfer) {
      event.dataTransfer.dropEffect = "copy";
    }
  });
  window.addEventListener("dragleave", (event) => {
    if (dragDepth === 0) {
      return;
    }
    dragDepth = Math.max(0, dragDepth - 1);
    if (dragDepth === 0 || event.relatedTarget === null) {
      dragDepth = 0;
      dom.dapDropOverlay.classList.add("hidden");
    }
  });
  window.addEventListener("drop", (event) => {
    const files = Array.from(event.dataTransfer?.files ?? []);
    if (files.length === 0) {
      return;
    }
    event.preventDefault();
    dragDepth = 0;
    dom.dapDropOverlay.classList.add("hidden");
    const dapFile = files.find((candidate) =>
      candidate.name.toLowerCase().endsWith(".dap"),
    );
    if (!dapFile) {
      const message = "请拖入 .dap 文件";
      appendLog("error", `DAP 预览失败：${message}`);
      showToast(`DAP 预览失败：${message}`);
      return;
    }
    if (files.length > 1) {
      showToast("一次预览一个 DAP 包，已选择第一个 .dap 文件");
    }
    void loadDapFile(dapFile);
  });

  window.addEventListener("keydown", (event) => {
    const target = event.target;
    const typing =
      target instanceof HTMLInputElement ||
      target instanceof HTMLSelectElement ||
      target instanceof HTMLTextAreaElement;
    if (
      !dom.inputModal.classList.contains("hidden") &&
      event.key === "Escape"
    ) {
      event.preventDefault();
      finishInput(false);
      return;
    }
    if (typing || !dom.inputModal.classList.contains("hidden")) {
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
      void reloadApp("reload");
    }
  });

  const resizeObserver = new ResizeObserver(() => renderer.updateScale());
  resizeObserver.observe(dom.deviceWrap);
  window.addEventListener("resize", () => renderer.updateScale());
  document.addEventListener(
    "pointerdown",
    () => {
      audio.resume();
    },
    { once: true },
  );
}

function initialize(): void {
  soundEnabled = loadBoolean("lumi-sim-sound", true);
  showRefresh = loadBoolean("lumi-sim-refresh", true);
  wifiEnabled = loadBoolean("lumi-sim-wifi", true);
  dom.soundToggle.checked = soundEnabled;
  dom.refreshToggle.checked = showRefresh;
  dom.wifiToggle.checked = wifiEnabled;
  audio.setEnabled(soundEnabled);

  renderer = new CanvasRenderer(
    dom.displayCanvas,
    dom.refreshCanvas,
    dom.deviceWrap,
    dom.deviceScreen,
    scheduleChromeUpdate,
  );
  renderer.setShowRefresh(showRefresh);
  updateChrome();

  sessionId = resolveSessionId();
  client = new SimulatorClient();
  client.onEvent((snapshot) => {
    if (!currentApp || snapshot.appId !== currentApp.key) {
      return;
    }
    if (snapshot.generation < generation) {
      return;
    }
    applySnapshot(snapshot, { reason: "event" });
  });
  bindEvents();

  dom.luaInfo.textContent = "Lua 5.4 · WASM · 标签页隔离";
  setConnection("connecting");
  const hasApps = loadApps();
  if (!hasApps) {
    setConnection("offline");
    return;
  }

  const query = new URLSearchParams(window.location.search);
  const requestedApp = query.get("app");
  const rememberedApp = loadString("lumi-sim-app", "");
  const matchesApp = (app: BundledApp, value: string | null) =>
    value !== null &&
    (app.key === value ||
      app.id === value ||
      app.sourceDirectory === value);
  const preferred =
    apps.find((app) => matchesApp(app, requestedApp))
      ?.key ??
    apps.find((app) => matchesApp(app, rememberedApp))
      ?.key ??
    apps[0]!.key;
  const orientation = loadString("lumi-sim-orientation", "portrait");
  void launchApp(preferred, orientation);
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", initialize, { once: true });
} else {
  initialize();
}
