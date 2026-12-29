import type {
  LocalDapSource,
  SimCommand,
  SimSnapshot,
  WorkerRequest,
  WorkerResponse,
} from "./protocol";

interface PendingRequest {
  resolve: (snapshot: SimSnapshot) => void;
  reject: (error: Error) => void;
}

export class SimulatorClient {
  private readonly worker: Worker;
  private readonly pending = new Map<number, PendingRequest>();
  private readonly eventListeners = new Set<(snapshot: SimSnapshot) => void>();
  private nextId = 1;

  constructor() {
    this.worker = new Worker(new URL("./worker.ts", import.meta.url), {
      type: "module",
      name: "lumi-lua-simulator",
    });
    this.worker.onmessage = (event: MessageEvent<WorkerResponse>) => {
      const message = event.data;
      if (message.type === "event") {
        for (const listener of this.eventListeners) {
          listener(message.snapshot);
        }
        return;
      }
      const pending = this.pending.get(message.id);
      if (!pending) {
        return;
      }
      this.pending.delete(message.id);
      if (message.ok) {
        pending.resolve(message.snapshot);
      } else {
        pending.reject(new Error(message.error));
      }
    };
    this.worker.onerror = (event) => {
      const error = new Error(
        event.message || "Simulator worker terminated unexpectedly",
      );
      for (const pending of this.pending.values()) {
        pending.reject(error);
      }
      this.pending.clear();
    };
  }

  onEvent(listener: (snapshot: SimSnapshot) => void): () => void {
    this.eventListeners.add(listener);
    return () => this.eventListeners.delete(listener);
  }

  launch(
    appId: string,
    width: number,
    height: number,
    sessionId: string,
    localApp?: LocalDapSource,
    wifiEnabled = true,
  ): Promise<SimSnapshot> {
    return this.request({
      type: "launch",
      appId,
      width,
      height,
      sessionId,
      wifiEnabled,
      ...(localApp ? { localApp } : {}),
    });
  }

  command(command: SimCommand): Promise<SimSnapshot> {
    return this.request({ type: "command", command });
  }

  reload(): Promise<SimSnapshot> {
    return this.request({ type: "reload" });
  }

  clearData(): Promise<SimSnapshot> {
    return this.request({ type: "clear-data" });
  }

  setWifi(enabled: boolean): Promise<SimSnapshot> {
    return this.request({ type: "set-wifi", enabled });
  }

  dispose(): void {
    this.worker.terminate();
    for (const pending of this.pending.values()) {
      pending.reject(new Error("Simulator worker disposed"));
    }
    this.pending.clear();
    this.eventListeners.clear();
  }

  private request(
    payload:
      | Omit<Extract<WorkerRequest, { type: "launch" }>, "id">
      | Omit<Extract<WorkerRequest, { type: "command" }>, "id">
      | Omit<Extract<WorkerRequest, { type: "reload" }>, "id">
      | Omit<Extract<WorkerRequest, { type: "clear-data" }>, "id">
      | Omit<Extract<WorkerRequest, { type: "set-wifi" }>, "id">,
  ): Promise<SimSnapshot> {
    const id = this.nextId;
    this.nextId += 1;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.worker.postMessage({ ...payload, id } as WorkerRequest);
    });
  }
}
