/// <reference types="bun" />

import { describe, expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import path from "node:path";
import { buildDapArchive, scanApps } from "../build/apps";
import { buildBrowserLua } from "../build/lua-bundle";
import { crc32 } from "../build/zip";
import { VirtualFileSystem } from "../src/file-system";

const projectRoot = path.resolve(import.meta.dir, "..");
const repoRoot = path.resolve(projectRoot, "../..");

describe("bundled web assets", () => {
  test("scans apps with their source, manifest, and icon", async () => {
    const scanned = await scanApps(path.join(repoRoot, "apps"));
    const app = scanned.publicApps.find((candidate) => candidate.id === "2048");
    expect(app).toBeDefined();
    expect(app?.name).toBe("2048");
    expect(app?.manifestError).toBeNull();
    expect(app?.iconDataUrl?.startsWith("data:image/png;base64,")).toBe(true);
    expect(scanned.sources["2048"]?.main).toContain("function on_init()");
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
    const archive = await buildDapArchive(
      path.join(repoRoot, "apps"),
      "2048",
    );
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
    expect(entryCount).toBe(4);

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
      "payload/main.lua",
    ]);
    expect(names.some((name) => name.includes("data/"))).toBe(false);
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
