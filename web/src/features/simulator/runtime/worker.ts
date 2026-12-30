import { LuaFactory } from "wasmoon";
import wasmUrl from "wasmoon/dist/glue.wasm?url";
import runtimeSource from "virtual:lumi-runtime";
import { appSources } from "virtual:lumi-app-sources";
import { VirtualFileSystem } from "./file-system";
import { LuaSession, type LuaApp } from "./lua-session";
import { BrowserFetchNetwork, type BrowserNetworkResult } from "./network";
import {
  type CommandRequest,
  type LaunchRequest,
  type LuaItem,
  type SimSnapshot,
  type WorkerRequest,
  type WorkerResponse,
} from "./protocol";
import { IndexedDbFileStore } from "./storage";

const workerScope = self as unknown as {
  onmessage: ((event: MessageEvent<WorkerRequest>) => void) | null;
  postMessage(message: WorkerResponse, transfer?: Transferable[]): void;
};

const factory = new LuaFactory(wasmUrl);
const MIN_TIMER_MS = 20;

let requestQueue: Promise<void> = Promise.resolve();
let session: LuaSession | null = null;
let files: VirtualFileSystem | null = null;
let store: IndexedDbFileStore | null = null;
let currentSourceKey = "";
let currentApp: LuaApp | null = null;
let currentSessionId = "";
let wifiEnabled = true;
let currentNetwork: BrowserFetchNetwork | null = null;
let generation = 0;
let sessionStartedAt = 0;

interface ScheduledTimer {
  ms: number;
  repeat: boolean;
  handle: ReturnType<typeof setTimeout> | null;
}

const timers = new Map<number, ScheduledTimer>();

function clearTimer(id: number): void {
  const timer = timers.get(id);
  if (timer?.handle != null) {
    clearTimeout(timer.handle);
  }
  timers.delete(id);
}

function clearAllTimers(): void {
  for (const timer of timers.values()) {
    if (timer.handle != null) {
      clearTimeout(timer.handle);
    }
  }
  timers.clear();
}

function armTimer(id: number): void {
  const timer = timers.get(id);
  if (!timer || !session || session.hasExited || timer.ms <= 0) {
    return;
  }
  if (timer.handle != null) {
    clearTimeout(timer.handle);
  }
  const activeSession = session;
  const delay = Math.max(timer.ms, MIN_TIMER_MS);
  timer.handle = setTimeout(() => {
    timer.handle = null;
    enqueue(async () => {
      if (session !== activeSession || session.hasExited) {
        return;
      }
      if (!timer.repeat) {
        timers.delete(id);
      }
      try {
        const result = dispatchLua({ cmd: "timer", timer_id: id });
        updateTimerFromItems(result.items);
        if (
          timer.repeat &&
          timers.get(id) === timer &&
          !session.hasExited
        ) {
          armTimer(id);
        }
        workerScope.postMessage({
          type: "event",
          snapshot: makeSnapshot(result.items),
        });
      } catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        workerScope.postMessage({
          type: "event",
          snapshot: makeSnapshot(
            [
              {
                type: "error",
                source: "timer",
                text: message,
              },
            ],
            message,
          ),
        });
      }
    });
  }, delay);
}

function updateTimerFromItems(items: LuaItem[]): boolean {
  let updated = false;
  for (const item of items) {
    if (item.type === "timer") {
      updated = true;
      const action = String(item.action ?? "set");
      if (action === "clear") {
        clearAllTimers();
        continue;
      }
      const id = Number(item.id) || 0;
      clearTimer(id);
      const milliseconds = Math.max(0, Math.floor(Number(item.ms) || 0));
      if (action === "set" && milliseconds > 0) {
        timers.set(id, {
          ms: milliseconds,
          repeat: item.repeat_flag === true,
          handle: null,
        });
        armTimer(id);
      }
    } else if (item.type === "exit") {
      updated = true;
      clearAllTimers();
    }
  }
  return updated;
}

function elapsedMilliseconds(): number {
  return Math.max(0, Math.floor(performance.now() - sessionStartedAt));
}

function dispatchLua(
  command: Record<string, unknown>,
): { items: LuaItem[] } {
  if (!session) {
    throw new Error("No Lua session is running");
  }
  return session.dispatch({
    ...command,
    now_ms: elapsedMilliseconds(),
  });
}

function makeSnapshot(
  items: LuaItem[],
  fallbackError: string | null = null,
): SimSnapshot {
  if (!session || !files) {
    throw new Error("No Lua session is running");
  }
  return {
    appId: currentSourceKey,
    generation,
    items,
    state: session.currentState,
    exited: session.hasExited,
    lastError: session.error ?? fallbackError,
  };
}

function closeSession(): void {
  clearAllTimers();
  currentNetwork?.cancelAll();
  currentNetwork = null;
  if (session) {
    try {
      session.close();
    } catch {
      // The engine may already be unusable after a runtime failure.
    }
    session = null;
  }
}

function resolveLaunchApp(request: LaunchRequest): LuaApp {
  if (request.localApp) {
    const local = request.localApp;
    if (!local.id || !local.main) {
      throw new Error("Invalid local DAP package");
    }
    return {
      id: local.id,
      name: local.name || local.id,
      main: local.main,
      version: local.version,
      capabilities: local.capabilities,
      files: local.files,
    };
  }
  const source = appSources[request.appId];
  if (!source) {
    throw new Error(`Unknown app: ${request.appId}`);
  }
  return source;
}

async function createSession(
  app: LuaApp,
  width: number,
  height: number,
): Promise<SimSnapshot> {
  if (!files) {
    throw new Error("Virtual filesystem is not ready");
  }
  const appRoot = `/apps/${app.id}/payload`;
  const appPath = `${appRoot}/main.lua`;
  files.write(appPath, app.main);
  for (const [relativePath, data] of Object.entries(app.files ?? {})) {
    if (
      relativePath.startsWith("/") ||
      relativePath.includes("\\") ||
      relativePath.split("/").some((part) => !part || part === "." || part === "..")
    ) {
      continue;
    }
    files.write(`${appRoot}/${relativePath}`, data);
  }
  const sessionGeneration = generation;
  let sessionReady = false;
  const pendingResults: Array<{
    id: number;
    result: BrowserNetworkResult;
  }> = [];

  const deliverResult = (id: number, result: BrowserNetworkResult): void => {
    if (!sessionReady) {
      pendingResults.push({ id, result });
      return;
    }
    enqueue(async () => {
      if (
        sessionGeneration !== generation ||
        !session ||
        session.hasExited
      ) {
        return;
      }
      try {
        const dispatched = dispatchLua({
          cmd: "net_result",
          id,
          ok: result.ok,
          status: result.status,
          payload: result.payload,
        });
        updateTimerFromItems(dispatched.items);
        workerScope.postMessage({
          type: "event",
          snapshot: makeSnapshot(dispatched.items),
        });
      } catch (error) {
        const message =
          error instanceof Error ? error.message : String(error);
        workerScope.postMessage({
          type: "event",
          snapshot: makeSnapshot(
            [
              {
                type: "error",
                source: "net",
                text: message,
              },
            ],
            message,
          ),
        });
      }
    });
  };

  const network = new BrowserFetchNetwork({
    enabled: () => wifiEnabled,
    onResult: deliverResult,
  });
  currentNetwork = network;
  sessionStartedAt = performance.now();
  session = await LuaSession.create({
    factory,
    runtimeSource,
    app,
    files,
    width,
    height,
    network,
  });
  sessionReady = true;
  for (const pending of pendingResults.splice(0)) {
    deliverResult(pending.id, pending.result);
  }

  const items = session.initialItems;
  updateTimerFromItems(items);
  return makeSnapshot(items);
}

async function createVirtualFilesystem(
  sessionId: string,
  storageKey: string,
  runtimeAppId: string,
): Promise<void> {
  const storedStore = new IndexedDbFileStore(sessionId, storageKey);
  let stored: Record<string, string> = {};
  try {
    stored = await storedStore.load();
    store = storedStore;
  } catch {
    store = null;
  }

  const dataPrefix = `/data/${runtimeAppId}/`;
  const initialFiles: Record<string, string> = {};
  for (const [filePath, data] of Object.entries(stored)) {
    if (filePath.startsWith(dataPrefix)) {
      initialFiles[filePath] = data;
    }
  }
  files = new VirtualFileSystem(initialFiles, (filePath, data) => {
    if (
      !filePath.startsWith(dataPrefix) ||
      !store ||
      store !== storedStore
    ) {
      return;
    }
    const pending =
      data === null
        ? storedStore.remove(filePath)
        : storedStore.write(filePath, data);
    void pending.catch(() => {});
  });
}

async function handleLaunch(request: LaunchRequest): Promise<SimSnapshot> {
  const app = resolveLaunchApp(request);
  closeSession();
  generation += 1;
  wifiEnabled = request.wifiEnabled !== false;
  clearAllTimers();
  currentSourceKey = request.appId;
  currentApp = app;
  currentSessionId = request.sessionId;
  files = null;
  store = null;
  await createVirtualFilesystem(
    currentSessionId,
    currentSourceKey,
    app.id,
  );
  return createSession(app, request.width, request.height);
}

async function handleReload(): Promise<SimSnapshot> {
  if (!session || !files || !currentApp) {
    throw new Error("No app is running");
  }
  const width = session.currentState.panel_width;
  const height = session.currentState.panel_height;
  closeSession();
  generation += 1;
  clearAllTimers();
  return createSession(currentApp, width, height);
}

async function handleClear(): Promise<SimSnapshot> {
  if (!session || !files || !currentApp) {
    throw new Error("No app is running");
  }
  const width = session.currentState.panel_width;
  const height = session.currentState.panel_height;
  closeSession();
  generation += 1;
  clearAllTimers();
  files.clearDirectory(`/data/${currentApp.id}`);
  if (store) {
    await store.clear();
  }
  return createSession(currentApp, width, height);
}

function handleCommand(request: CommandRequest): SimSnapshot {
  const result = dispatchLua(request.command);
  updateTimerFromItems(result.items);
  return makeSnapshot(result.items);
}

async function handleRequest(request: WorkerRequest): Promise<SimSnapshot> {
  switch (request.type) {
    case "launch":
      return handleLaunch(request);
    case "command":
      return handleCommand(request);
    case "reload":
      return handleReload();
    case "clear-data":
      return handleClear();
    case "set-wifi": {
      wifiEnabled = request.enabled === true;
      if (!session || session.hasExited) {
        return makeSnapshot([]);
      }
      const result = dispatchLua({
        cmd: "wifi",
        connected: wifiEnabled,
        ssid: wifiEnabled ? "Simulator Wi-Fi" : "",
      });
      updateTimerFromItems(result.items);
      return makeSnapshot(result.items);
    }
  }
}

function reportFailure(id: number, error: unknown): void {
  const message =
    error instanceof Error
      ? error.message
      : typeof error === "string"
        ? error
        : JSON.stringify(error);
  workerScope.postMessage({
    id,
    type: "response",
    ok: false,
    error: message || "Unknown simulator error",
  });
}

function enqueue(task: () => Promise<void>): void {
  requestQueue = requestQueue.then(task, task).catch(() => {});
}

workerScope.onmessage = (event) => {
  const request = event.data;
  enqueue(async () => {
    try {
      const snapshot = await handleRequest(request);
      workerScope.postMessage({
        id: request.id,
        type: "response",
        ok: true,
        snapshot,
      });
    } catch (error) {
      reportFailure(request.id, error);
    }
  });
};

