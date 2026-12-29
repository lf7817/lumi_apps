import { describe, expect, test } from "vitest";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LuaFactory } from "wasmoon";
import {
  LuaSession,
  type LuaNetworkBridge,
} from "../../src/features/simulator/runtime/lua-session";
import { VirtualFileSystem } from "../../src/features/simulator/runtime/file-system";
import type { LuaItem } from "../../src/features/simulator/runtime/protocol";

const projectRoot = fileURLToPath(new URL("../..", import.meta.url));
const repoRoot = path.resolve(projectRoot, "..");
const runtimeSource = readFileSync(
  path.join(repoRoot, "tools", "simulator_runtime.lua"),
  "utf8",
);
const wasmPath = path.join(
  projectRoot,
  "node_modules",
  "wasmoon",
  "dist",
  "glue.wasm",
);

const main = `
local request_id = nil
function on_init()
  local id, err = net.request({
    url = "https://example.test/data",
    method = "GET",
    headers = { ["Accept"] = "application/json" },
    timeout_ms = 5000,
  })
  request_id = id
  local status = net.status()
  local sys_connected, sys_ssid, sys_radio = sys.wifi_status()
  gfx.clear(255)
  gfx.text(
    20,
    20,
    "init=" .. tostring(id) .. ":" .. tostring(err)
      .. ":wifi=" .. tostring(status.connected),
    24,
    gfx.G.INK
  )
  gfx.text(
    20,
    40,
    "syswifi=" .. tostring(sys_connected) .. ":" .. tostring(sys_ssid)
      .. ":" .. tostring(sys_radio),
    24,
    gfx.G.INK
  )
  gfx.flush("page")
end
function on_draw() end
function on_net(id, ok, status, payload)
  gfx.text(
    20,
    60,
    "net=" .. tostring(id) .. ":" .. tostring(ok)
      .. ":" .. tostring(status) .. ":" .. tostring(payload),
    24,
    gfx.G.INK
  )
end
function on_wifi(connected, ssid)
  gfx.text(
    20,
    100,
    "wifi=" .. tostring(connected) .. ":" .. tostring(ssid),
    24,
    gfx.G.INK
  )
end
function on_key(key)
  if key == 2 then
    request_id = net.get("https://example.test/second")
  elseif key == 0 then
    net.cancel(request_id)
  end
end
`;

function texts(items: LuaItem[]): string[] {
  return items
    .filter((item) => item.op === "text")
    .map((item) => String(item.text));
}

function onlineNetwork(
  record: { requests: unknown[]; canceled: number[] },
): LuaNetworkBridge {
  return {
    connected: () => true,
    request: (options) => {
      record.requests.push(options);
      return 41 + record.requests.length;
    },
    cancel: (id) => {
      record.canceled.push(id);
    },
    status: () => ({
      wifi_on: true,
      connected: true,
      ssid: "Simulator Wi-Fi",
      level: 3,
      active: record.requests.length,
      max_slots: 4,
    }),
    wifiEnsure: () => {},
    openWifi: () => {},
  };
}

describe("browser Lua network bridge", () => {
  test("returns a request id and delivers net_result to on_net", async () => {
    const record = { requests: [] as unknown[], canceled: [] as number[] };
    const files = new VirtualFileSystem({
      "/apps/net-test/payload/main.lua": main,
    });
    const session = await LuaSession.create({
      factory: new LuaFactory(wasmPath),
      runtimeSource,
      app: { id: "net-test", name: "Network Test", main },
      files,
      width: 684,
      height: 1216,
      network: onlineNetwork(record),
    });
    try {
      expect(
        texts(session.initialItems).some((text) =>
          text.includes("init=42:nil:wifi=true"),
        ),
      ).toBe(true);
      expect(texts(session.initialItems)).toContain(
        "syswifi=true:Simulator Wi-Fi:true",
      );
      expect(record.requests).toHaveLength(1);
      expect(
        (record.requests[0] as { url?: string }).url,
      ).toBe("https://example.test/data");

      const result = session.dispatch({
        cmd: "net_result",
        id: 42,
        ok: true,
        status: 200,
        payload: "hello",
      });
      expect(texts(result.items)).toContain("net=42:true:200:hello");

      const offline = session.dispatch({
        cmd: "wifi",
        connected: false,
        ssid: "",
      });
      expect(texts(offline.items)).toContain("wifi=false:");
      const backOnline = session.dispatch({
        cmd: "wifi",
        connected: true,
        ssid: "Simulator Wi-Fi",
      });
      expect(texts(backOnline.items)).toContain("wifi=true:Simulator Wi-Fi");

      session.dispatch({ cmd: "key", key: 2 });
      session.dispatch({ cmd: "key", key: 0 });
      expect(record.canceled).toEqual([43]);
    } finally {
      session.close();
    }
  });

  test("reports no_wifi when the simulator Wi-Fi is disabled", async () => {
    const files = new VirtualFileSystem({
      "/apps/net-test/payload/main.lua": main,
    });
    const offline: LuaNetworkBridge = {
      connected: () => false,
      request: () => 1,
      cancel: () => {},
      status: () => ({
        wifi_on: false,
        connected: false,
        ssid: "",
        level: 0,
        active: 0,
        max_slots: 4,
      }),
      wifiEnsure: () => {},
      openWifi: () => {},
    };
    const session = await LuaSession.create({
      factory: new LuaFactory(wasmPath),
      runtimeSource,
      app: { id: "net-test", name: "Network Test", main },
      files,
      width: 684,
      height: 1216,
      network: offline,
    });
    try {
      expect(
        texts(session.initialItems).some((text) =>
          text.includes("init=nil:no_wifi:wifi=false"),
        ),
      ).toBe(true);
      expect(texts(session.initialItems)).toContain("syswifi=false::false");
    } finally {
      session.close();
    }
  });
});
