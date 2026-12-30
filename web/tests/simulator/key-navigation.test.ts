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

type AppCase = {
  id: string;
  name: string;
  primary: string;
  seed?: Record<string, string>;
};

const BOXOBAN_SEED = JSON.stringify({
  version: 2,
  last_level: 1,
  seen_help: true,
  records: [],
  states: {},
});

const APPS: AppCase[] = [
  { id: "2048", name: "2048", primary: "开始" },
  {
    id: "boxoban",
    name: "推箱子",
    primary: "继续",
    seed: { "/data/boxoban/save.json": BOXOBAN_SEED },
  },
  { id: "magic-tower-classic", name: "魔塔·经典", primary: "开始" },
];

async function bootApp(app: AppCase, landscape: boolean) {
  const source = loadAppSource(app.id);
  const files = new VirtualFileSystem({
    ...source.initialFiles,
    ...app.seed,
  });
  const session = await LuaSession.create({
    factory: new LuaFactory(wasmPath),
    runtimeSource,
    app: {
      id: app.id,
      name: app.name,
      main: source.main,
      files: source.files,
    },
    files,
    width: landscape ? 1216 : 684,
    height: landscape ? 684 : 1216,
  });
  return session;
}

function physicalKeys(landscape: boolean) {
  return landscape ? { left: 2, right: 0 } : { left: 0, right: 2 };
}

function labelFor(session: LuaSession, key: number) {
  return session.currentState.keys[key === 0 ? 0 : 1];
}

describe("unified soft-key navigation", () => {
  for (const landscape of [false, true]) {
    const orientation = landscape ? "landscape" : "portrait";

    for (const app of APPS) {
      test(`${app.id} exits on physical left and advances on physical right (${orientation})`, async () => {
        const keys = physicalKeys(landscape);
        const session = await bootApp(app, landscape);
        try {
          expect(session.initialError).toBeNull();
          expect(labelFor(session, keys.left)).toBe("退出");
          expect(labelFor(session, keys.right)).toBe(app.primary);

          session.dispatch({
            cmd: "key",
            key: keys.right,
            now_ms: 1000,
          });
          expect(session.error).toBeNull();
          expect(session.hasExited).toBe(false);

          if (app.id === "boxoban") {
            expect(labelFor(session, keys.left)).toBe("选关");
            expect(labelFor(session, keys.right)).toContain("撤销");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1100 });
            expect(labelFor(session, keys.left)).toBe("卷册");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1200 });
            expect(labelFor(session, keys.left)).toBe("退出");
            expect(session.hasExited).toBe(false);
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1300 });
            expect(session.hasExited).toBe(true);
          } else if (app.id === "2048") {
            expect(labelFor(session, keys.left)).toBe("返回");
            expect(labelFor(session, keys.right)).toBe("撤销");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1100 });
            expect(session.hasExited).toBe(false);
            expect(labelFor(session, keys.left)).toBe("退出");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1200 });
            expect(session.hasExited).toBe(true);
          } else {
            expect(labelFor(session, keys.left)).toBe("跳过");
            expect(labelFor(session, keys.right)).toBe("继续");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1100 });
            expect(labelFor(session, keys.left)).toBe("返回");
            expect(labelFor(session, keys.right)).toBe("菜单");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1200 });
            expect(session.hasExited).toBe(false);
            expect(labelFor(session, keys.left)).toBe("退出");
            session.dispatch({ cmd: "key", key: keys.left, now_ms: 1300 });
            expect(session.hasExited).toBe(true);
          }
        } finally {
          session.close();
        }
      });
    }
  }
});
