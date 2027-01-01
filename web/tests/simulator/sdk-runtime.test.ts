import { describe, expect, test } from "vitest";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LuaFactory } from "wasmoon";
import { VirtualFileSystem } from "../../src/features/simulator/runtime/file-system";
import { LuaSession } from "../../src/features/simulator/runtime/lua-session";
import { readZip } from "../../src/features/simulator/runtime/zip";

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
const pixelPng = Uint8Array.from(
  Buffer.from(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=",
    "base64",
  ),
);

describe("DAP v1 SDK runtime compatibility", () => {
  test("loads the modular parking app through browser require", async () => {
    const main = readFileSync(
      path.join(repoRoot, "apps", "parking", "src", "main.lua"),
      "utf8",
    );
    const contact = readFileSync(
      path.join(repoRoot, "apps", "parking", "src", "lib", "contact.lua"),
      "utf8",
    );
    const pinyin = readFileSync(
      path.join(repoRoot, "apps", "parking", "src", "lib", "pinyin.lua"),
      "utf8",
    );
    const files = new VirtualFileSystem({
      "/apps/lf7817.parking/payload/main.lua": main,
      "/apps/lf7817.parking/payload/lib/contact.lua": contact,
      "/apps/lf7817.parking/payload/lib/pinyin.lua": pinyin,
    });
    const session = await LuaSession.create({
      factory: new LuaFactory(wasmPath),
      runtimeSource,
      app: {
        id: "lf7817.parking",
        name: "停车码",
        main,
        files: {
          "lib/contact.lua": contact,
          "lib/pinyin.lua": pinyin,
        },
      },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(session.initialError).toBeNull();
      expect(session.initialState.keys).toEqual(["退出", "填号码"]);
    } finally {
      session.close();
    }
  });

  test("runs the firmware require probe in the browser runtime", async () => {
    const probeMain = readFileSync(
      path.join(repoRoot, "tools", "require-probe", "src", "main.lua"),
      "utf8",
    );
    const probeModule = readFileSync(
      path.join(repoRoot, "tools", "require-probe", "src", "lib", "probe.lua"),
      "utf8",
    );
    const files = new VirtualFileSystem({
      "/apps/lf7817.require-probe/payload/main.lua": probeMain,
      "/apps/lf7817.require-probe/payload/lib/probe.lua": probeModule,
    });
    const session = await LuaSession.create({
      factory: new LuaFactory(wasmPath),
      runtimeSource,
      app: {
        id: "lf7817.require-probe",
        name: "Require Probe",
        main: probeMain,
        files: { "lib/probe.lua": probeModule },
      },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(session.initialError).toBeNull();
      const texts = session.initialItems
        .filter((item) => item.op === "text")
        .map((item) => String(item.text));
      expect(texts).toContain("Firmware require check: PASS");
      expect(texts).toContain("OK");
      expect(texts).toContain("REUSED");
      expect(texts).toContain("REJECTED");
    } finally {
      session.close();
    }
  });

  test("supports modules, assets, streaming fs, multi timers, text wrapping, lock and zip", async () => {
    const main = `
local helper = require("lib.helper")
local timer_a, timer_b

function on_init()
  assert(helper.answer == 42, "module require failed")
  assert(fs.read_asset("data/info.txt") == "asset", "read_asset failed")

  assert(fs.write("stream.bin", "abcdef") == true)
  assert(fs.write_chunk("stream.bin", 2, "XY") == 2)
  assert(fs.read_chunk("stream.bin", 0, 4) == "abXY")
  assert(fs.rename("stream.bin", "moved.bin") == true)
  assert(fs.stat("moved.bin").size == 6)
  local entries = fs.readdir("")
  assert(#entries >= 1)

  local lines, next_offset = gfx.measure_lines(180, "第一行\\nsecond line", 24, false, 4)
  assert(lines == 2, "measure_lines: " .. tostring(lines))
  assert(next_offset == #"第一行\\nsecond line" + 1)
  local drawn, drawn_next = gfx.text_lines(20, 40, 300, "one two", 24, false, 13, 4)
  assert(drawn == 1 or drawn == 2)
  assert(drawn_next > 1)

  local ok, total = zip.pack("bundle.zip", {
    { name = "hello.txt", data = "hello" },
    { name = "from-file.txt", file = "moved.bin" },
  })
  assert(ok == true and total > 0, tostring(ok))

  timer_a = assert(sys.timer_start(100, true))
  timer_b = assert(sys.timer_start(200, false))
  assert(timer_a == 1 and timer_b == 2)
  local third = sys.timer_start(300, true)
  assert(third == 3)
  assert(sys.timer_cancel(third) == true)

  local orientation = sys.orientation()
  assert(orientation.land == false and orientation.flip == false)
  assert(sys.set_orientation(true, true) == true)
  assert(sys.mem().limit == 393216)
  assert(sys.caps().multi_timer == true)

  assert(lock.set_overlay({ base = "paper", items = {} }) == true)
  local lock_status = lock.status()
  assert(lock_status.active == true and lock_status.has_overlay == true)
end

function on_draw()
  gfx.clear()
  local image_ok, image_width, image_height = gfx.image("pixel.png", 20, 240, 120, 80, "fit")
  assert(image_ok == true and image_width == 1 and image_height == 1)
  assert(gfx.qr(20, 360, 160, "https://example.com") == true)
  gfx.text(20, 20, "sdk", 24, false, gfx.G.INK)
  gfx.flush("page")
end

function on_timer(now_ms, timer_id)
  assert(type(now_ms) == "number")
  if timer_id == timer_b then
    assert(fs.write("timer.txt", tostring(timer_id)) == true)
  end
end
`;
    const files = new VirtualFileSystem({
      "/apps/sdk.test/payload/main.lua": main,
      "/apps/sdk.test/payload/lib/helper.lua": "return { answer = 42 }",
      "/apps/sdk.test/payload/data/info.txt": "asset",
    });
    files.writeBytes("/data/sdk.test/pixel.png", pixelPng);
    const session = await LuaSession.create({
      factory: new LuaFactory(wasmPath),
      runtimeSource,
      app: {
        id: "sdk.test",
        name: "SDK Test",
        main,
        files: {
          "lib/helper.lua": "return { answer = 42 }",
          "data/info.txt": "asset",
        },
      },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(session.initialError).toBeNull();
      expect(session.currentState.orientation).toBe("landscape");
      expect(session.currentState.bar).toBe("left");
      expect(files.read("/data/sdk.test/moved.bin")).toBe("abXYef");
      expect(
        session.initialItems.some(
          (item) =>
            item.op === "image" &&
            item.iw === 1 &&
            item.ih === 1 &&
            String(item.data).startsWith("data:image/png;base64,"),
        ),
      ).toBe(true);
      expect(
        session.initialItems.filter(
          (item) => item.op === "fill" && item.y >= 370 && item.y < 520,
        ).length,
      ).toBeGreaterThan(20);

      const zipBytes = files.readBytes("/data/sdk.test/bundle.zip")!;
      const entries = await readZip(zipBytes);
      expect([...entries.keys()]).toEqual(["hello.txt", "from-file.txt"]);
      expect(new TextDecoder().decode(entries.get("hello.txt"))).toBe("hello");
      expect(new TextDecoder().decode(entries.get("from-file.txt"))).toBe(
        "abXYef",
      );
      const restored = new VirtualFileSystem(
        Object.fromEntries(files.entries()),
      );
      expect(restored.readBytes("/data/sdk.test/bundle.zip")).toEqual(
        zipBytes,
      );

      const timerSets = session.initialItems.filter(
        (item) => item.type === "timer" && item.action === "set",
      );
      expect(timerSets.map((item) => item.id)).toEqual([1, 2, 3]);
      expect(
        session.initialItems.some(
          (item) =>
            item.type === "timer" &&
            item.action === "cancel" &&
            item.id === 3,
        ),
      ).toBe(true);

      session.dispatch({ cmd: "timer", timer_id: 2 });
      expect(files.read("/data/sdk.test/timer.txt")).toBe("2");
    } finally {
      session.close();
    }
  });
});
