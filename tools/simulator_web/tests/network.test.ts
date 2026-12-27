/// <reference types="bun" />

import { describe, expect, test } from "bun:test";
import {
  BrowserFetchNetwork,
  type BrowserNetworkResult,
} from "../src/network";

function deferredResult(
  networkRef: { current: BrowserFetchNetwork | null },
  enabled: () => boolean,
  fetchImpl: typeof fetch,
) {
  let resolveResult!: (result: BrowserNetworkResult) => void;
  const result = new Promise<BrowserNetworkResult>((resolve) => {
    resolveResult = resolve;
  });
  networkRef.current = new BrowserFetchNetwork({
    enabled,
    fetchImpl,
    onResult: (_id, next) => resolveResult(next),
  });
  return { result, network: networkRef.current };
}

describe("browser fetch network bridge", () => {
  test("fetches online and preserves HTTP status and body", async () => {
    let enabled = true;
    let seenUrl = "";
    let seenInit: RequestInit | undefined;
    const fetchImpl = (async (input: RequestInfo | URL, init?: RequestInit) => {
      seenUrl = String(input);
      seenInit = init;
      return new Response('{"ok":true}', {
        status: 200,
        headers: { "content-type": "application/json" },
      });
    }) as typeof fetch;
    const ref: { current: BrowserFetchNetwork | null } = { current: null };
    const { result, network } = deferredResult(ref, () => enabled, fetchImpl);
    const id = network.request({
      url: "https://api.open-meteo.com/v1/forecast?x=1",
      method: "GET",
      headers: {
        Accept: "application/json",
        "User-Agent": "should-not-reach-browser-fetch",
      },
      timeout_ms: 5000,
      max_bytes: 4096,
    });
    expect(id).toBeGreaterThan(0);
    expect(await result).toEqual({
      ok: true,
      status: 200,
      payload: '{"ok":true}',
    });
    expect(seenUrl).toBe("https://api.open-meteo.com/v1/forecast?x=1");
    const headers = new Headers(seenInit?.headers);
    expect(headers.get("accept")).toBe("application/json");
    expect(headers.get("user-agent")).toBeNull();

    enabled = false;
    expect(network.connected()).toBe(false);
    expect(network.request({ url: "https://example.test" })).toBe(0);
    expect(network.status().connected).toBe(false);
  });

  test("cancels in-flight requests without delivering a callback", async () => {
    let aborted = false;
    const fetchImpl = ((_: RequestInfo | URL, init?: RequestInit) =>
      new Promise<Response>((_resolve, reject) => {
        init?.signal?.addEventListener("abort", () => {
          aborted = true;
          reject(new DOMException("Aborted", "AbortError"));
        });
      })) as typeof fetch;
    let callbacks = 0;
    const network = new BrowserFetchNetwork({
      enabled: () => true,
      fetchImpl,
      onResult: () => {
        callbacks += 1;
      },
    });
    const id = network.request({ url: "https://example.test/slow" });
    expect(id).toBeGreaterThan(0);
    network.cancel(id);
    await Promise.resolve();
    expect(aborted).toBe(true);
    expect(callbacks).toBe(0);
    expect(network.status().active).toBe(0);
  });

  test("enforces the four request slot limit", async () => {
    const fetchImpl = ((
      _input: RequestInfo | URL,
      _init?: RequestInit,
    ) => new Promise<Response>(() => {})) as typeof fetch;
    const network = new BrowserFetchNetwork({
      enabled: () => true,
      fetchImpl,
      onResult: () => {},
    });
    const ids = [
      network.request({ url: "https://example.test/1" }),
      network.request({ url: "https://example.test/2" }),
      network.request({ url: "https://example.test/3" }),
      network.request({ url: "https://example.test/4" }),
    ];
    expect(ids.every((id) => id > 0)).toBe(true);
    expect(network.request({ url: "https://example.test/5" })).toBe(0);
    expect(network.status().active).toBe(4);
    network.cancelAll();
    expect(network.status().active).toBe(0);
  });
});
