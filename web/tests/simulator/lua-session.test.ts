import { describe, expect, test } from "vitest";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LuaFactory } from "wasmoon";
import { LuaSession } from "../../src/features/simulator/runtime/lua-session";
import { VirtualFileSystem } from "../../src/features/simulator/runtime/file-system";
import type { LuaItem } from "../../src/features/simulator/runtime/protocol";
import { loadAppSource } from "./app-source";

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
const source2048 = loadAppSource("2048");

function createFactory(): LuaFactory {
  return new LuaFactory(wasmPath);
}

function findItems(items: LuaItem[], type: string): LuaItem[] {
  return items.filter((item) => item.type === type);
}

describe("browser Lua session", () => {
  test("boots the bundled 2048 app with the expected viewport", async () => {
    const files = new VirtualFileSystem(source2048.initialFiles);
    const session = await LuaSession.create({
      factory: createFactory(),
      runtimeSource,
      app: {
        id: "2048",
        name: "2048",
        main: source2048.main,
        files: source2048.files,
      },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(session.initialError).toBeNull();
      expect(session.initialExited).toBe(false);
      expect(session.initialState.panel_width).toBe(684);
      expect(session.initialState.panel_height).toBe(1216);
      expect(session.initialState.width).toBe(684);
      expect(session.initialState.height).toBe(1182);
      expect(session.initialState.bar).toBe("bottom");
      expect(session.initialState.keys).toEqual(["退出", "开始"]);
      expect(
        session.initialItems.some(
          (item) => item.op === "flush" || item.type === "screen",
        ),
      ).toBe(true);

      const resized = session.dispatch({
        cmd: "resize",
        width: 1216,
        height: 684,
      });
      expect(session.currentState.orientation).toBe("landscape");
      expect(session.currentState.width).toBe(1182);
      expect(session.currentState.height).toBe(684);
      expect(session.currentState.bar).toBe("right");
      expect(session.currentState.keys).toEqual(["开始", "退出"]);
      expect(findItems(resized.items, "screen").length).toBeGreaterThan(0);
    } finally {
      session.close();
    }
  });

  test("bridges fs, lfs, timers, and exit through the virtual filesystem", async () => {
    const main = `
local writes = 0
local function draw()
  local value = tostring(fs.read("value.txt") or "missing")
  gfx.clear(255)
  gfx.text(20, 20, "value=" .. value, 24, gfx.G.INK)
  gfx.flush("page")
end
function on_init()
  assert(fs.write("value.txt", "hello") == true)
  local entries = fs.list("")
  assert(entries[1] == "value.txt", "unexpected fs.list: " .. tostring(entries[1]))
  sys.set_timer(25)
end
function on_draw()
  draw()
end
function on_timer()
  writes = writes + 1
  assert(fs.write("timer.txt", "fired-" .. writes) == true)
  sys.set_timer(25)
end
function on_exit()
  assert(fs.write("exit.txt", "done") == true)
end
`;
    const files = new VirtualFileSystem({
      "/apps/test/payload/main.lua": main,
    });
    const session = await LuaSession.create({
      factory: createFactory(),
      runtimeSource,
      app: { id: "test", name: "Test", main },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(files.read("/data/test/value.txt")).toBe("hello");
      expect(findItems(session.initialItems, "timer")[0]?.ms).toBe(25);

      const timerResult = session.dispatch({ cmd: "timer" });
      expect(files.read("/data/test/timer.txt")).toBe("fired-1");
      expect(findItems(timerResult.items, "timer")[0]?.ms).toBe(25);

      const exitResult = session.dispatch({ cmd: "exit" });
      expect(session.hasExited).toBe(true);
      expect(files.read("/data/test/exit.txt")).toBe("done");
      expect(findItems(exitResult.items, "exit").length).toBe(1);
    } finally {
      session.close();
    }

    const restored = new VirtualFileSystem({
      "/apps/test/payload/main.lua": main,
      "/data/test/value.txt": files.read("/data/test/value.txt")!,
    });
    const nextSession = await LuaSession.create({
      factory: createFactory(),
      runtimeSource,
      app: { id: "test", name: "Test", main },
      files: restored,
      width: 684,
      height: 1216,
    });
    try {
      expect(
        nextSession.initialItems.some(
          (item) =>
            item.op === "text" && String(item.text).includes("value=hello"),
        ),
      ).toBe(true);
    } finally {
      nextSession.close();
    }
  });

  test("exposes DAP manifest version and capabilities through sys.app_info", async () => {
    const main = `
local info = sys.app_info()
assert(info.id == "demo.app", "id: " .. tostring(info.id))
assert(info.name == "Demo", "name: " .. tostring(info.name))
assert(info.version == "2.3.4", "version: " .. tostring(info.version))
assert(#info.capabilities == 2, "capabilities: " .. tostring(#info.capabilities))
assert(info.capabilities[1] == "STORAGE.FILES", "cap1")
assert(info.capabilities[2] == "LOCK.CAPTURE", "cap2")
function on_init()
  gfx.clear(255)
  gfx.text(20, 20, info.version, 24, gfx.G.INK)
  gfx.flush("page")
end
`;
    const files = new VirtualFileSystem({
      "/apps/demo.app/payload/main.lua": main,
    });
    const session = await LuaSession.create({
      factory: createFactory(),
      runtimeSource,
      app: {
        id: "demo.app",
        name: "Demo",
        main,
        version: "2.3.4",
        capabilities: ["STORAGE.FILES", "LOCK.CAPTURE"],
      },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(session.initialError).toBeNull();
      expect(session.initialExited).toBe(false);
    } finally {
      session.close();
    }
  });
});
