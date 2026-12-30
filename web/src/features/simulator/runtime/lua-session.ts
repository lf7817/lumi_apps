import type { LuaFactory, LuaEngine } from "wasmoon";
import { buildBrowserLua } from "./lua-bundle";
import {
  defaultUiState,
  type LuaItem,
  type SimUiState,
} from "./protocol";
import type { VirtualFileSystem } from "./file-system";

export interface LuaApp {
  id: string;
  name: string;
  main: string;
  version?: string;
  capabilities?: string[];
  files?: Record<string, string>;
}

export interface LuaNetworkBridge {
  connected(): boolean;
  request(options: unknown): number;
  cancel(id: number): void;
  status(): unknown;
  wifiEnsure(): void;
  openWifi(): void;
}

export interface LuaSessionOptions {
  factory: LuaFactory;
  runtimeSource: string;
  app: LuaApp;
  files: VirtualFileSystem;
  width: number;
  height: number;
  network?: LuaNetworkBridge;
}

export interface LuaDispatchResult {
  items: LuaItem[];
}

function parseOutput(output: string): LuaItem[] {
  const items: LuaItem[] = [];
  for (const line of output.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed) {
      continue;
    }
    try {
      const value: unknown = JSON.parse(trimmed);
      if (value && typeof value === "object" && !Array.isArray(value)) {
        const item = value as LuaItem;
        if (item.type !== "done") {
          items.push(item);
        }
      }
    } catch {
      items.push({
        type: "log",
        level: "stderr",
        text: trimmed,
      });
    }
  }
  return items;
}

function applyStateSnapshot(
  state: SimUiState,
  items: LuaItem[],
): { exited: boolean; lastError: string | null } {
  let exited = false;
  let lastError: string | null = null;
  for (const item of items) {
    if (item.type === "state") {
      const keys = Array.isArray(item.keys) ? item.keys : [null, null];
      Object.assign(state, {
        keys: [keys[0] ?? null, keys[1] ?? null],
        keys_visible: item.keys_visible !== false,
        drag_mode: item.drag_mode === true,
        timer_ms: Math.max(0, Number(item.timer_ms) || 0),
        keep_awake: item.keep_awake !== false,
        dark: item.dark === true,
        orientation:
          typeof item.orientation === "string"
            ? item.orientation
            : state.orientation,
        width: Number(item.width) || state.width,
        height: Number(item.height) || state.height,
        panel_width: Number(item.panel_width) || state.panel_width,
        panel_height: Number(item.panel_height) || state.panel_height,
        bar:
          item.bar === "none" ||
          item.bar === "left" ||
          item.bar === "right" ||
          item.bar === "bottom"
            ? item.bar
            : state.bar,
        bar_size: Math.max(0, Number(item.bar_size) || 0),
      });
    } else if (item.type === "screen") {
      state.width = Number(item.width) || state.width;
      state.height = Number(item.height) || state.height;
      state.panel_width = Number(item.panel_width) || state.panel_width;
      state.panel_height = Number(item.panel_height) || state.panel_height;
      if (
        item.bar === "none" ||
        item.bar === "left" ||
        item.bar === "right" ||
        item.bar === "bottom"
      ) {
        state.bar = item.bar;
      }
      if (typeof item.orientation === "string") {
        state.orientation = item.orientation;
      }
      state.bar_size = Math.max(0, Number(item.bar_size) || state.bar_size);
    } else if (item.type === "timer") {
      state.timer_ms = Math.max(0, Number(item.ms) || 0);
    } else if (item.type === "exit") {
      exited = true;
      state.timer_ms = 0;
    } else if (item.type === "error") {
      const text = String(item.text ?? "Unknown Lua error");
      lastError = text.split("\n")[0] || "Unknown Lua error";
    }
  }
  return { exited, lastError };
}

export class LuaSession {
  readonly initialState: SimUiState;
  readonly initialItems: LuaItem[];
  readonly initialExited: boolean;
  readonly initialError: string | null;

  private exited = false;
  private lastError: string | null = null;
  private closed = false;

  private constructor(
    private readonly engine: LuaEngine,
    private readonly dispatchLine: (line: string) => string,
    private readonly state: SimUiState,
    initialItems: LuaItem[],
  ) {
    this.initialItems = initialItems;
    const meta = applyStateSnapshot(this.state, initialItems);
    this.exited = meta.exited;
    this.lastError = meta.lastError;
    this.initialExited = this.exited;
    this.initialError = this.lastError;
    this.initialState = { ...this.state, keys: [...this.state.keys] };
  }

  static async create(options: LuaSessionOptions): Promise<LuaSession> {
    const engine = await options.factory.createEngine();
    const appDir = `/apps/${options.app.id}`;
    const dataDir = `/data/${options.app.id}`;

    engine.global.set("__lumi_host_read", (path: unknown) =>
      options.files.read(String(path)),
    );
    engine.global.set("__lumi_host_write", (path: unknown, data: unknown) =>
      options.files.write(String(path), String(data)),
    );
    engine.global.set("__lumi_host_read_bytes", (path: unknown) => {
      const data = options.files.readBytes(String(path));
      if (!data) {
        return "-";
      }
      let encoded = "";
      for (const byte of data) {
        encoded += byte.toString(16).padStart(2, "0");
      }
      return encoded;
    });
    engine.global.set(
      "__lumi_host_write_bytes",
      (path: unknown, encoded: unknown) => {
        if (typeof encoded !== "string") {
          return false;
        }
        if (encoded.length % 2 !== 0 || /[^0-9a-f]/i.test(encoded)) {
          return false;
        }
        const bytes = new Uint8Array(encoded.length / 2);
        for (let index = 0; index < bytes.length; index += 1) {
          bytes[index] = Number.parseInt(
            encoded.slice(index * 2, index * 2 + 2),
            16,
          );
        }
        return options.files.writeBytes(
          String(path),
          bytes,
        );
      },
    );
    engine.global.set("__lumi_host_remove", (path: unknown) =>
      options.files.remove(String(path)),
    );
    engine.global.set("__lumi_host_list", (path: unknown) =>
      options.files.list(String(path)),
    );
    engine.global.set(
      "__lumi_host_net_connected",
      () => options.network?.connected() === true,
    );
    engine.global.set(
      "__lumi_host_net_request",
      (encoded: unknown) => {
        if (!options.network) {
          return 0;
        }
        try {
          return options.network.request(JSON.parse(String(encoded)));
        } catch {
          return 0;
        }
      },
    );
    engine.global.set(
      "__lumi_host_net_cancel",
      (id: unknown) => {
        options.network?.cancel(Number(id) || 0);
        return true;
      },
    );
    engine.global.set(
      "__lumi_host_net_status",
      () => JSON.stringify(options.network?.status() ?? {}),
    );
    engine.global.set(
      "__lumi_host_wifi_ensure",
      () => {
        options.network?.wifiEnsure();
        return true;
      },
    );
    engine.global.set(
      "__lumi_host_open_wifi",
      () => {
        options.network?.openWifi();
        return true;
      },
    );

    try {
      const runtime = buildBrowserLua(options.runtimeSource, {
        appDir,
        dataDir,
        panelWidth: options.width,
        panelHeight: options.height,
        appId: options.app.id,
        appName: options.app.name,
        version: options.app.version,
        capabilities: options.app.capabilities,
      });
      engine.doStringSync(runtime);
      const takeOutput = engine.global.get("__lumi_take_output") as () => string;
      const initialItems = parseOutput(takeOutput());
      const dispatchLine = engine.global.get("__lumi_dispatch_line") as (
        line: string,
      ) => string;
      const state = defaultUiState(
        options.width,
        options.height,
        options.width,
        options.height,
      );
      return new LuaSession(engine, dispatchLine, state, initialItems);
    } catch (error) {
      engine.global.close();
      throw error;
    }
  }

  get currentState(): SimUiState {
    return { ...this.state, keys: [...this.state.keys] };
  }

  get hasExited(): boolean {
    return this.exited;
  }

  get error(): string | null {
    return this.lastError;
  }

  dispatch(command: Record<string, unknown>): LuaDispatchResult {
    if (this.closed) {
      throw new Error("Lua session is closed");
    }
    const output = this.dispatchLine(JSON.stringify(command));
    const items = parseOutput(output);
    const meta = applyStateSnapshot(this.state, items);
    if (meta.exited) {
      this.exited = true;
    }
    if (meta.lastError) {
      this.lastError = meta.lastError;
    }
    return { items };
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.engine.global.close();
  }
}
