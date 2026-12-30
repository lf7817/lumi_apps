import { describe, expect, test } from "vitest";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LuaFactory } from "wasmoon";
import { VirtualFileSystem } from "../../src/features/simulator/runtime/file-system";
import { LuaSession } from "../../src/features/simulator/runtime/lua-session";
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
const source = loadAppSource("2048");

async function bootApp() {
  const files = new VirtualFileSystem(source.initialFiles);
  const session = await LuaSession.create({
    factory: new LuaFactory(wasmPath),
    runtimeSource,
    app: {
      id: "2048",
      name: "2048",
      main: source.main,
      files: source.files,
    },
    files,
    width: 684,
    height: 1216,
  });
  return { session, files };
}

function hasFullRefresh(items: Array<Record<string, any>>) {
  return items.some(
    (item) => item.op === "flush" && item.mode === "full",
  );
}

describe("2048 full refresh settings", () => {
  test("defaults to 30 steps and exposes refresh options and manual refresh", async () => {
    const { session, files } = await bootApp();
    try {
      let now = 1000;
      session.dispatch({ cmd: "key", key: 2, now_ms: now });
      expect(session.error).toBeNull();
      const saved = JSON.parse(files.read("/data/2048/save.json")!);
      expect(saved.settings.full_refresh_steps).toBe(30);
      expect(saved.settings.show_hint).toBeUndefined();

      now += 200;
      session.dispatch({
        cmd: "touch",
        ev: "down",
        x: 631,
        y: 49,
        now_ms: now,
      });
      session.dispatch({
        cmd: "touch",
        ev: "up",
        x: 631,
        y: 49,
        now_ms: now + 50,
      });

      now += 200;
      session.dispatch({ cmd: "touch", ev: "down", x: 121, y: 888, now_ms: now });
      session.dispatch({ cmd: "touch", ev: "up", x: 121, y: 888, now_ms: now + 50 });
      expect(
        JSON.parse(files.read("/data/2048/save.json")!).settings
          .full_refresh_steps,
      ).toBe(10);

      now += 200;
      session.dispatch({ cmd: "touch", ev: "down", x: 415, y: 888, now_ms: now });
      session.dispatch({ cmd: "touch", ev: "up", x: 415, y: 888, now_ms: now + 50 });
      expect(
        JSON.parse(files.read("/data/2048/save.json")!).settings
          .full_refresh_steps,
      ).toBe(30);

      now += 200;
      session.dispatch({ cmd: "touch", ev: "down", x: 526, y: 982, now_ms: now });
      const result = session.dispatch({
        cmd: "touch",
        ev: "up",
        x: 526,
        y: 982,
        now_ms: now + 50,
      });
      expect(hasFullRefresh(result.items)).toBe(true);
      expect(session.error).toBeNull();
    } finally {
      session.close();
    }
  });

  test("uses the selected step count for automatic game full refresh", async () => {
    const { session, files } = await bootApp();
    try {
      let now = 1000;
      session.dispatch({ cmd: "key", key: 2, now_ms: now });

      now += 200;
      for (const point of [
        [631, 49],
        [121, 888],
        [526, 982],
      ]) {
        session.dispatch({
          cmd: "touch",
          ev: "down",
          x: point[0],
          y: point[1],
          now_ms: now,
        });
        session.dispatch({
          cmd: "touch",
          ev: "up",
          x: point[0],
          y: point[1],
          now_ms: now + 50,
        });
        now += 200;
      }
      expect(
        JSON.parse(files.read("/data/2048/save.json")!).settings
          .full_refresh_steps,
      ).toBe(10);

      session.dispatch({ cmd: "key", key: 0, now_ms: now });
      now += 200;

      const commands = [
        { cmd: "swipe", dir: 1 },
        { cmd: "vswipe", dir: -1 },
        { cmd: "swipe", dir: -1 },
        { cmd: "vswipe", dir: 1 },
      ] as const;
      let sawFull = false;
      for (let index = 0; index < 80; index += 1) {
        now += 200;
        const result = session.dispatch({
          ...commands[index % commands.length]!,
          now_ms: now,
        });
        if (hasFullRefresh(result.items)) {
          sawFull = true;
        }
      }
      expect(sawFull).toBe(true);
      expect(session.error).toBeNull();
    } finally {
      session.close();
    }
  });
});
