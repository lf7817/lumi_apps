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
const SWIPES = [
  { cmd: "swipe", dir: 1 },
  { cmd: "vswipe", dir: -1 },
  { cmd: "swipe", dir: -1 },
  { cmd: "vswipe", dir: 1 },
] as const;

async function bootApp(
  appId: string,
  name: string,
  initialFiles: Record<string, string> = {},
) {
  const source = loadAppSource(appId);
  const writes: string[] = [];
  const files = new VirtualFileSystem(
    {
      ...source.initialFiles,
      ...initialFiles,
    },
    (filePath, data) => {
      if (data !== null && filePath === `/data/${appId}/save.json`) {
        writes.push(data);
      }
    },
  );
  const session = await LuaSession.create({
    factory: new LuaFactory(wasmPath),
    runtimeSource,
    app: {
      id: appId,
      name,
      main: source.main,
      files: source.files,
    },
    files,
    width: 684,
    height: 1216,
  });
  return { session, files, writes };
}

describe("application save throttling", () => {
  test("2048 batches moves and flushes on timer, checkpoint, and exit", async () => {
    const { session, files, writes } = await bootApp("2048", "2048");
    let now = 1000;
    session.dispatch({ cmd: "key", key: 2, now_ms: now });
    expect(session.error).toBeNull();
    expect(writes.length).toBe(1);
    expect(JSON.parse(writes[0]!).game.size).toBe(4);

    for (let index = 0; index < 12; index += 1) {
      now += 200;
      session.dispatch({ ...SWIPES[index % SWIPES.length]!, now_ms: now });
    }
    expect(session.error).toBeNull();
    expect(writes.length).toBe(1);

    now += 31000;
    session.dispatch({ cmd: "timer", now_ms: now });
    expect(writes.length).toBe(2);
    expect(JSON.parse(writes.at(-1)!).game.elapsed_ms).toBeGreaterThan(30000);

    session.dispatch({ cmd: "key", key: 0, now_ms: now + 200 });
    expect(writes.length).toBe(3);
    const saved = JSON.parse(files.read("/data/2048/save.json")!);
    expect(saved.game).toBeDefined();

    session.dispatch({ cmd: "exit", now_ms: now + 400 });
    expect(writes.length).toBe(3);
    session.close();
  });

  test("2048 flushes after the dirty-change limit without writing every move", async () => {
    const { session, writes } = await bootApp("2048", "2048");
    let now = 1000;
    session.dispatch({ cmd: "key", key: 2, now_ms: now });
    for (let index = 0; index < 120; index += 1) {
      now += 200;
      session.dispatch({ ...SWIPES[index % SWIPES.length]!, now_ms: now });
    }
    expect(session.error).toBeNull();
    expect(writes.length).toBeGreaterThanOrEqual(2);
    expect(writes.length).toBeLessThan(12);
    expect(JSON.parse(writes.at(-1)!).records).toBeDefined();
    session.close();
  });

  test("2048 keeps autosave off by omitting the game block", async () => {
    const seed = {
      "/data/2048/save.json": JSON.stringify({
        settings: {
          board_size: 4,
          confirm_new: true,
          show_hint: true,
          autosave: false,
          sound: true,
        },
        records: {
          "4": { best: 100, tile: 16, games: 2, wins: 0 },
        },
      }),
    };
    const { session, files, writes } = await bootApp("2048", "2048", seed);
    let now = 1000;
    session.dispatch({ cmd: "key", key: 2, now_ms: now });
    for (let index = 0; index < 8; index += 1) {
      now += 200;
      session.dispatch({ ...SWIPES[index % SWIPES.length]!, now_ms: now });
    }
    session.dispatch({ cmd: "key", key: 0, now_ms: now + 200 });
    session.dispatch({ cmd: "exit", now_ms: now + 400 });
    const saved = JSON.parse(files.read("/data/2048/save.json")!);
    expect(saved.settings.autosave).toBe(false);
    expect(saved.game).toBeUndefined();
    expect(writes.length).toBe(2);
    session.close();
  });

  test("boxoban batches moves and restores a residual level state", async () => {
    const first = await bootApp("boxoban", "推箱子");
    let now = 1000;
    first.session.dispatch({ cmd: "key", key: 2, now_ms: now });
    expect(first.session.error).toBeNull();
    expect(first.writes.length).toBe(1);

    now += 200;
    first.session.dispatch({ cmd: "key", key: 2, now_ms: now });
    expect(first.writes.length).toBe(2);

    for (let index = 0; index < 12; index += 1) {
      now += 200;
      first.session.dispatch({
        ...SWIPES[index % SWIPES.length]!,
        now_ms: now,
      });
    }
    expect(first.writes.length).toBe(2);

    first.session.dispatch({ cmd: "exit", now_ms: now + 400 });
    expect(first.writes.length).toBe(3);
    first.session.close();

    const firstSavedText = first.files.read("/data/boxoban/save.json")!;
    const firstSaved = JSON.parse(firstSavedText);
    expect(firstSaved.version).toBe(2);
    const firstState = firstSaved.states["1"];
    expect(firstState.moves).toBeGreaterThan(0);
    const firstMoves = firstState.moves;

    const second = await bootApp("boxoban", "推箱子", {
      "/data/boxoban/save.json": firstSavedText,
    });
    let resumeNow = 50000;
    second.session.dispatch({ cmd: "key", key: 2, now_ms: resumeNow });
    for (let index = 0; index < 8; index += 1) {
      resumeNow += 200;
      second.session.dispatch({
        ...SWIPES[index % SWIPES.length]!,
        now_ms: resumeNow,
      });
    }
    second.session.dispatch({ cmd: "exit", now_ms: resumeNow + 400 });
    const secondSaved = JSON.parse(
      second.files.read("/data/boxoban/save.json")!,
    );
    expect(secondSaved.states["1"].moves).toBeGreaterThanOrEqual(
      firstMoves,
    );
    second.session.close();
  });

  test("boxoban flushes after the dirty-change limit without writing every move", async () => {
    const { session, writes } = await bootApp("boxoban", "推箱子");
    let now = 1000;
    session.dispatch({ cmd: "key", key: 2, now_ms: now });
    now += 200;
    session.dispatch({ cmd: "key", key: 2, now_ms: now });
    for (let index = 0; index < 120; index += 1) {
      now += 200;
      session.dispatch({ ...SWIPES[index % SWIPES.length]!, now_ms: now });
    }
    expect(session.error).toBeNull();
    expect(writes.length).toBeGreaterThanOrEqual(3);
    expect(writes.length).toBeLessThan(12);
    expect(JSON.parse(writes.at(-1)!).version).toBe(2);
    session.close();
  });
});
