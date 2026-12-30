import { describe, expect, test } from "vitest";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LuaFactory } from "wasmoon";
import { scanApps } from "../../build/apps";
import { packOfficialDap } from "../../build/official-dap";
import { buildBrowserLua } from "../../src/features/simulator/runtime/lua-bundle";
import {
  crc32,
  createZip,
  readZip,
} from "../../src/features/simulator/runtime/zip";
import { parseDapPackage } from "../../src/features/simulator/runtime/dap-package";
import { VirtualFileSystem } from "../../src/features/simulator/runtime/file-system";
import { LuaSession } from "../../src/features/simulator/runtime/lua-session";

const projectRoot = fileURLToPath(new URL("../..", import.meta.url));
const repoRoot = path.resolve(projectRoot, "..");
const packerPath = path.join(repoRoot, "tools", "pack_dap.py");

function packOfficialApp(appDirectory: string, appId: string) {
  return packOfficialDap({
    appDir: path.join(repoRoot, "apps", appDirectory),
    appId,
    packerPath,
  });
}

async function deflateRaw(data: Uint8Array): Promise<Uint8Array> {
  const buffer = new ArrayBuffer(data.byteLength);
  new Uint8Array(buffer).set(data);
  const stream = new Blob([buffer])
    .stream()
    .pipeThrough(new CompressionStream("deflate-raw"));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

async function createTestZip(
  entries: Array<{ name: string; data: Uint8Array; deflate?: boolean }>,
): Promise<Uint8Array> {
  const prepared = [];
  for (const entry of entries) {
    const name = new TextEncoder().encode(entry.name);
    const compressed = entry.deflate
      ? await deflateRaw(entry.data)
      : entry.data;
    prepared.push({
      name,
      compressed,
      uncompressed: entry.data,
      method: entry.deflate ? 8 : 0,
      crc: crc32(entry.data),
    });
  }
  let localSize = 0;
  let centralSize = 0;
  for (const entry of prepared) {
    localSize += 30 + entry.name.length + entry.compressed.length;
    centralSize += 46 + entry.name.length;
  }
  const output = new Uint8Array(localSize + centralSize + 22);
  const view = new DataView(output.buffer);
  let offset = 0;
  const u16 = (value: number) => {
    view.setUint16(offset, value, true);
    offset += 2;
  };
  const u32 = (value: number) => {
    view.setUint32(offset, value >>> 0, true);
    offset += 4;
  };
  const bytes = (value: Uint8Array) => {
    output.set(value, offset);
    offset += value.length;
  };
  const localOffsets: number[] = [];
  for (const entry of prepared) {
    localOffsets.push(offset);
    u32(0x04034b50);
    u16(20);
    u16(0);
    u16(entry.method);
    u16(0);
    u16(0x0021);
    u32(entry.crc);
    u32(entry.compressed.length);
    u32(entry.uncompressed.length);
    u16(entry.name.length);
    u16(0);
    bytes(entry.name);
    bytes(entry.compressed);
  }
  const centralOffset = offset;
  prepared.forEach((entry, index) => {
    u32(0x02014b50);
    u16(20);
    u16(20);
    u16(0);
    u16(entry.method);
    u16(0);
    u16(0x0021);
    u32(entry.crc);
    u32(entry.compressed.length);
    u32(entry.uncompressed.length);
    u16(entry.name.length);
    u16(0);
    u16(0);
    u16(0);
    u16(0);
    u32(0);
    u32(localOffsets[index] ?? 0);
    bytes(entry.name);
  });
  const centralEnd = offset;
  u32(0x06054b50);
  u16(0);
  u16(0);
  u16(prepared.length);
  u16(prepared.length);
  u32(centralEnd - centralOffset);
  u32(centralOffset);
  u16(0);
  return output;
}

describe("bundled web assets", () => {
  test("scans apps with their source, manifest, and icon", async () => {
    const scanned = await scanApps(path.join(repoRoot, "apps"));
    const app = scanned.publicApps.find(
      (candidate) => candidate.id === "lf7817.2048",
    );
    expect(app).toBeDefined();
    expect(app?.key).toBe("lf7817.2048");
    expect(app?.sourceDirectory).toBe("2048");
    expect(app?.origin).toBe("source");
    expect(app?.name).toBe("2048");
    expect(app?.manifestError).toBeNull();
    expect(app?.iconDataUrl?.startsWith("data:image/png;base64,")).toBe(true);
    expect(scanned.sources["lf7817.2048"]?.main).toBe(
      readFileSync(
        path.join(repoRoot, "apps", "2048", "src", "main.lua"),
        "utf8",
      ),
    );
    expect(scanned.sources["lf7817.2048"]?.files["lib/board.lua"]).toBe(
      readFileSync(
        path.join(repoRoot, "apps", "2048", "src", "lib", "board.lua"),
        "utf8",
      ),
    );
  });

  test("replaces the stdin transport in the shared Lua runtime", () => {
    const runtimeSource = readFileSync(
      path.join(repoRoot, "tools", "simulator_runtime.lua"),
      "utf8",
    );
    const browserRuntime = buildBrowserLua(runtimeSource, {
      appDir: "/apps/2048",
      dataDir: "/data/2048",
      panelWidth: 684,
      panelHeight: 1216,
      appId: "2048",
      appName: "2048",
    });
    expect(browserRuntime).not.toContain("for line in host_io.lines() do");
    expect(browserRuntime).toContain("function __lumi_dispatch_line(line)");
    expect(browserRuntime).toContain('arg = {"/apps/2048", "/data/2048"');
    expect(() =>
      buildBrowserLua("function on_init() end", {
        appDir: "/apps/a",
        dataDir: "/data/a",
        panelWidth: 684,
        panelHeight: 1216,
        appId: "a",
        appName: "A",
      }),
    ).toThrow("stdin loop");
  });

  test("builds a DAP download package", async () => {
    expect(crc32(new TextEncoder().encode("123456789"))).toBe(0xcbf43926);
    const archive = await packOfficialApp("2048", "lf7817.2048");
    expect(archive).not.toBeNull();
    if (!archive) {
      return;
    }

    const view = new DataView(
      archive.buffer,
      archive.byteOffset,
      archive.byteLength,
    );
    expect(view.getUint32(0, true)).toBe(0x04034b50);
    const eocd = archive.length - 22;
    expect(view.getUint32(eocd, true)).toBe(0x06054b50);
    const entryCount = view.getUint16(eocd + 10, true);
    expect(entryCount).toBe(5);

    const decoder = new TextDecoder();
    const names: string[] = [];
    let offset = view.getUint32(eocd + 16, true);
    for (let index = 0; index < entryCount; index += 1) {
      expect(view.getUint32(offset, true)).toBe(0x02014b50);
      const nameLength = view.getUint16(offset + 28, true);
      const extraLength = view.getUint16(offset + 30, true);
      const commentLength = view.getUint16(offset + 32, true);
      names.push(
        decoder.decode(
          archive.slice(offset + 46, offset + 46 + nameLength),
        ),
      );
      offset += 46 + nameLength + extraLength + commentLength;
    }
    expect(names).toEqual([
      "manifest.json",
      "payload/i18n.json",
      "payload/icons/read_0.png",
      "payload/lib/board.lua",
      "payload/main.lua",
    ]);
    expect(names.some((name) => name.includes("data/"))).toBe(false);

    const entries = await readZip(archive);
    expect([...entries.keys()]).toEqual(names);
    const manifest = JSON.parse(
      decoder.decode(entries.get("manifest.json")!),
    ) as {
      appId: string;
      name?: unknown;
      device: Array<{ icon: string }>;
    };
    expect(manifest.appId).toBe("lf7817.2048");
    expect(manifest.name).toBeUndefined();
    expect(manifest.device[0]?.icon).toBe("payload/icons/read_0.png");
    expect(
      JSON.parse(decoder.decode(entries.get("payload/i18n.json")!)),
    ).toEqual({
      "zh-Hans-CN": "2048",
      "zh-Hant-TW": "2048",
      "en-US": "2048",
    });
    const main = decoder.decode(entries.get("payload/main.lua")!);
    expect(main).toContain("function on_init()");

    const scanned = await scanApps(path.join(repoRoot, "apps"));
    expect(scanned.sources["lf7817.2048"]?.main).toBe(main);
    expect(scanned.sources["lf7817.2048"]?.files["main.lua"]).toBe(main);

    const parsed = await parseDapPackage(archive, "2048.dap");
    expect(parsed.appId).toBe("lf7817.2048");
    expect(parsed.name).toBe("2048");
    expect(parsed.version).toBe("1.0.0");
    expect(parsed.capabilities).toEqual([
      "STORAGE.FILES",
      "AUDIO.BUZZER",
    ]);
    expect(parsed.main).toBe(main);
    expect(parsed.fileName).toBe("2048.dap");
    expect(parsed.iconDataUrl?.startsWith("data:image/png;base64,")).toBe(
      true,
    );
  });

  test("reads deflated local DAP packages and rejects invalid ones", async () => {
    const archive = await packOfficialApp("2048", "lf7817.2048");
    expect(archive).not.toBeNull();
    if (!archive) {
      return;
    }
    const entries = await readZip(archive);
    const deflated = await createTestZip(
      [...entries.entries()].map(([name, data]) => ({
        name,
        data,
        deflate: true,
      })),
    );
    const parsed = await parseDapPackage(deflated, "2048-deflated.dap");
    expect(parsed.appId).toBe("lf7817.2048");
    expect(parsed.main).toContain("function on_init()");

    const missingManifest = createZip([
      {
        name: "payload/main.lua",
        data: new TextEncoder().encode("function on_init() end"),
      },
    ]);
    await expect(
      parseDapPackage(missingManifest, "broken.dap"),
    ).rejects.toThrow("manifest.json");

    const lmc1Archive = createZip([
      {
        name: "manifest.json",
        data: entries.get("manifest.json")!,
      },
      {
        name: "payload/i18n.json",
        data: entries.get("payload/i18n.json")!,
      },
      {
        name: "payload/icons/read_0.png",
        data: entries.get("payload/icons/read_0.png")!,
      },
      {
        name: "payload/main.lua",
        data: new TextEncoder().encode("LMC1encrypted"),
      },
    ]);
    await expect(parseDapPackage(lmc1Archive, "old.dap")).rejects.toThrow(
      "LMC1",
    );
  });

  test("runs a parsed local DAP package in the Lua runtime", async () => {
    const archive = await packOfficialApp("2048", "lf7817.2048");
    expect(archive).not.toBeNull();
    if (!archive) {
      return;
    }
    const entries = await readZip(archive);
    const deflated = await createTestZip(
      [...entries.entries()].map(([name, data]) => ({
        name,
        data,
        deflate: true,
      })),
    );
    const pkg = await parseDapPackage(deflated, "2048-deflated.dap");
    const appRoot = `/apps/${pkg.appId}/payload`;
    const files = new VirtualFileSystem({
      [`${appRoot}/main.lua`]: pkg.main,
      ...Object.fromEntries(
        Object.entries(pkg.files).map(([relativePath, data]) => [
          `${appRoot}/${relativePath}`,
          data,
        ]),
      ),
    });
    const session = await LuaSession.create({
      factory: new LuaFactory(
        path.join(
          projectRoot,
          "node_modules",
          "wasmoon",
          "dist",
          "glue.wasm",
        ),
      ),
      runtimeSource: readFileSync(
        path.join(repoRoot, "tools", "simulator_runtime.lua"),
        "utf8",
      ),
      app: {
        id: pkg.appId,
        name: pkg.name,
        main: pkg.main,
        files: pkg.files,
        version: pkg.version,
        capabilities: pkg.capabilities,
      },
      files,
      width: 684,
      height: 1216,
    });
    try {
      expect(session.initialError).toBeNull();
      expect(session.initialExited).toBe(false);
      expect(session.initialState.keys).toEqual(["退出", "开始"]);
    } finally {
      session.close();
    }
  });
});

describe("virtual filesystem", () => {
  test("lists direct children and clears only the requested directory", () => {
    const changes: Array<[string, string | null]> = [];
    const files = new VirtualFileSystem(
      {
        "/apps/demo/payload/main.lua": "return 1",
        "/data/demo/b.json": "{}",
        "/data/demo/sub/c.txt": "c",
        "/data/other/d.txt": "d",
      },
      (filePath, data) => changes.push([filePath, data]),
    );
    expect(files.list("/data/demo")).toEqual(["b.json", "sub"]);
    expect(files.list("/data/demo/sub")).toEqual(["c.txt"]);
    expect(files.remove("/data/demo/b.json")).toBe(true);
    expect(files.remove("/data/demo/b.json")).toBe(false);
    expect(files.read("/data/demo/b.json")).toBeUndefined();
    expect(files.clearDirectory("/data/demo")).toEqual([
      "/data/demo/sub/c.txt",
    ]);
    expect(files.exists("/data/other/d.txt")).toBe(true);
    expect(changes).toContainEqual(["/data/demo/b.json", null]);
  });
});
