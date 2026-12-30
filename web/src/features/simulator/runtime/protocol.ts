export type LuaItem = Record<string, any>;

export interface BundledApp {
  id: string;
  key: string;
  sourceDirectory?: string;
  origin: "source" | "dap";
  name: string;
  author: string;
  description: string;
  hasIcon: boolean;
  iconDataUrl: string | null;
  manifestError: string | null;
  version?: string;
  fileName?: string;
}

export interface SimUiState {
  keys: [string | null, string | null];
  keys_visible: boolean;
  drag_mode: boolean;
  timer_ms: number;
  keep_awake: boolean;
  dark: boolean;
  orientation: string;
  width: number;
  height: number;
  panel_width: number;
  panel_height: number;
  bar: "bottom" | "left" | "right" | "none";
  bar_size: number;
}

export interface SimSnapshot {
  appId: string;
  generation: number;
  items: LuaItem[];
  state: SimUiState;
  exited: boolean;
  lastError: string | null;
}

export type SimCommand =
  | { cmd: "touch"; ev: "down" | "move" | "up"; x: number; y: number }
  | { cmd: "swipe" | "vswipe"; dir: number }
  | { cmd: "key"; key: number }
  | { cmd: "resize"; width: number; height: number }
  | { cmd: "wake" }
  | { cmd: "input"; ok: boolean; text: string }
  | { cmd: "exit" };

export interface LaunchRequest {
  id: number;
  type: "launch";
  appId: string;
  width: number;
  height: number;
  sessionId: string;
  localApp?: LocalDapSource;
  wifiEnabled?: boolean;
}

export interface LocalDapSource {
  id: string;
  name: string;
  main: string;
  version?: string;
  capabilities?: string[];
  files?: Record<string, string>;
}

export interface CommandRequest {
  id: number;
  type: "command";
  command: SimCommand;
}

export interface ReloadRequest {
  id: number;
  type: "reload";
}

export interface ClearDataRequest {
  id: number;
  type: "clear-data";
}

export interface WifiRequest {
  id: number;
  type: "set-wifi";
  enabled: boolean;
}

export type WorkerRequest =
  | LaunchRequest
  | CommandRequest
  | ReloadRequest
  | ClearDataRequest
  | WifiRequest;

export interface WorkerSuccess {
  id: number;
  type: "response";
  ok: true;
  snapshot: SimSnapshot;
}

export interface WorkerFailure {
  id: number;
  type: "response";
  ok: false;
  error: string;
}

export interface WorkerEvent {
  type: "event";
  snapshot: SimSnapshot;
}

export type WorkerResponse = WorkerSuccess | WorkerFailure | WorkerEvent;

export function defaultUiState(
  width = 684,
  height = 1216,
  panelWidth = width,
  panelHeight = height,
): SimUiState {
  return {
    keys: [null, null],
    keys_visible: true,
    drag_mode: false,
    timer_ms: 0,
    keep_awake: false,
    dark: false,
    orientation: panelWidth > panelHeight ? "landscape" : "portrait",
    width,
    height,
    panel_width: panelWidth,
    panel_height: panelHeight,
    bar: panelWidth > panelHeight ? "right" : "bottom",
    bar_size: 34,
  };
}
