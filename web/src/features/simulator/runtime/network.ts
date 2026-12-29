export interface BrowserNetworkResult {
  ok: boolean;
  status: number;
  payload: string;
}

export interface BrowserNetworkStatus {
  wifi_on: boolean;
  connected: boolean;
  ssid: string;
  level: number;
  active: number;
  max_slots: number;
}

interface NetworkRecord {
  controller: AbortController;
  cancelled: boolean;
  timedOut: boolean;
  timeout: ReturnType<typeof setTimeout> | null;
}

interface NetworkRequest {
  url?: unknown;
  method?: unknown;
  headers?: unknown;
  body?: unknown;
  timeout_ms?: unknown;
  max_bytes?: unknown;
  follow_redirects?: unknown;
}

type FetchImplementation = typeof fetch;

const ALLOWED_METHODS = new Set([
  "GET",
  "POST",
  "PUT",
  "PATCH",
  "DELETE",
  "HEAD",
]);

function clampInteger(
  value: unknown,
  minimum: number,
  maximum: number,
  fallback: number,
): number {
  const number = Number(value);
  if (!Number.isFinite(number)) {
    return fallback;
  }
  return Math.min(maximum, Math.max(minimum, Math.floor(number)));
}

function byteLength(value: string): number {
  return new TextEncoder().encode(value).byteLength;
}

function errorText(error: unknown): string {
  if (error instanceof Error) {
    return error.message || error.name || "network_error";
  }
  return String(error || "network_error");
}

export class BrowserFetchNetwork {
  private readonly active = new Map<number, NetworkRecord>();
  private nextId = 0;

  constructor(
    private readonly options: {
      enabled: () => boolean;
      onResult: (id: number, result: BrowserNetworkResult) => void;
      fetchImpl?: FetchImplementation;
    },
  ) {}

  connected(): boolean {
    return this.options.enabled();
  }

  status(): BrowserNetworkStatus {
    const connected = this.connected();
    return {
      wifi_on: connected,
      connected,
      ssid: connected ? "Simulator Wi-Fi" : "",
      level: connected ? 3 : 0,
      active: this.active.size,
      max_slots: 4,
    };
  }

  request(raw: unknown): number {
    if (!this.connected() || this.active.size >= 4) {
      return 0;
    }
    const options: NetworkRequest =
      raw && typeof raw === "object"
        ? (raw as NetworkRequest)
        : {};
    const url = typeof options.url === "string" ? options.url : "";
    if (!/^https?:\/\//i.test(url)) {
      return 0;
    }
    const method = String(options.method || "GET").toUpperCase();
    if (!ALLOWED_METHODS.has(method)) {
      return 0;
    }

    const id = ++this.nextId;
    const controller = new AbortController();
    const record: NetworkRecord = {
      controller,
      cancelled: false,
      timedOut: false,
      timeout: null,
    };
    this.active.set(id, record);

    const timeoutMs = clampInteger(
      options.timeout_ms,
      1000,
      60000,
      15000,
    );
    const maxBytes = clampInteger(
      options.max_bytes,
      1,
      262144,
      262144,
    );
    record.timeout = setTimeout(() => {
      record.timedOut = true;
      controller.abort();
    }, timeoutMs);

    const headers = new Headers();
    if (options.headers && typeof options.headers === "object") {
      for (const [name, value] of Object.entries(
        options.headers as Record<string, unknown>,
      )) {
        const lower = name.toLowerCase();
        if (
          lower === "user-agent" ||
          lower === "cookie" ||
          lower === "host" ||
          lower === "content-length"
        ) {
          continue;
        }
        try {
          headers.set(name, String(value));
        } catch {
          // Browsers reject a small set of forbidden header names.
        }
      }
    }

    const init: RequestInit = {
      method,
      headers,
      signal: controller.signal,
      credentials: "omit",
      redirect: options.follow_redirects === false ? "manual" : "follow",
    };
    if (
      method !== "GET" &&
      method !== "HEAD" &&
      typeof options.body === "string"
    ) {
      init.body = options.body;
    }

    const fetchImpl = this.options.fetchImpl ?? fetch;
    void fetchImpl(url, init)
      .then(async (response) => {
        if (record.cancelled) {
          return;
        }
        if (response.type === "opaque") {
          this.finish(id, false, 0, "cors_blocked");
          return;
        }
        const payload = await response.text();
        if (record.cancelled) {
          return;
        }
        if (byteLength(payload) > maxBytes) {
          this.finish(id, false, 0, "response_too_large");
          return;
        }
        this.finish(id, true, response.status, payload);
      })
      .catch((error: unknown) => {
        if (record.cancelled) {
          return;
        }
        this.finish(
          id,
          false,
          0,
          record.timedOut ? "timeout" : errorText(error),
        );
      });

    return id;
  }

  cancel(id: number): void {
    const record = this.active.get(id);
    if (!record) {
      return;
    }
    record.cancelled = true;
    if (record.timeout !== null) {
      clearTimeout(record.timeout);
    }
    this.active.delete(id);
    record.controller.abort();
  }

  cancelAll(): void {
    for (const id of [...this.active.keys()]) {
      this.cancel(id);
    }
  }

  wifiEnsure(): void {}

  openWifi(): void {}

  private finish(
    id: number,
    ok: boolean,
    status: number,
    payload: string,
  ): void {
    const record = this.active.get(id);
    if (!record || record.cancelled) {
      return;
    }
    if (record.timeout !== null) {
      clearTimeout(record.timeout);
    }
    this.active.delete(id);
    this.options.onResult(id, { ok, status, payload });
  }
}
