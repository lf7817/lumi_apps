import { readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig, type Plugin, type ViteDevServer } from "vite";
import { buildDapArchive, scanApps } from "./build/apps.ts";

const projectRoot = fileURLToPath(new URL(".", import.meta.url));
const repoRoot = path.resolve(projectRoot, "../..");
const appsDir = path.join(repoRoot, "apps");
const runtimePath = path.join(repoRoot, "tools", "simulator_runtime.lua");

const VIRTUAL_PUBLIC_APPS = "virtual:lumi-apps";
const VIRTUAL_APP_SOURCES = "virtual:lumi-app-sources";
const VIRTUAL_RUNTIME = "virtual:lumi-runtime";

function resolvedId(id: string): string {
  return `\0${id}`;
}

function isWithin(filePath: string, directory: string): boolean {
  const resolved = path.resolve(filePath);
  const resolvedDirectory = path.resolve(directory);
  return (
    resolved === resolvedDirectory ||
    resolved.startsWith(`${resolvedDirectory}${path.sep}`)
  );
}

function invalidateLumiModules(server: ViteDevServer): void {
  for (const id of [
    VIRTUAL_PUBLIC_APPS,
    VIRTUAL_APP_SOURCES,
    VIRTUAL_RUNTIME,
  ]) {
    const module = server.moduleGraph.getModuleById(resolvedId(id));
    if (module) {
      server.moduleGraph.invalidateModule(module);
    }
  }
  server.ws.send({ type: "full-reload" });
}

function lumiBundledAssetsPlugin(): Plugin {
  return {
    name: "lumi-bundled-assets",
    resolveId(id) {
      if (
        id === VIRTUAL_PUBLIC_APPS ||
        id === VIRTUAL_APP_SOURCES ||
        id === VIRTUAL_RUNTIME
      ) {
        return resolvedId(id);
      }
      return null;
    },
    async load(id) {
      if (id === resolvedId(VIRTUAL_PUBLIC_APPS)) {
        const { publicApps } = await scanApps(appsDir);
        return `export const apps = ${JSON.stringify(publicApps)};`;
      }
      if (id === resolvedId(VIRTUAL_APP_SOURCES)) {
        const { sources } = await scanApps(appsDir);
        return `export const appSources = ${JSON.stringify(sources)};`;
      }
      if (id === resolvedId(VIRTUAL_RUNTIME)) {
        const source = await readFile(runtimePath, "utf8");
        return `export default ${JSON.stringify(source)};`;
      }
      return null;
    },
    configureServer(server) {
      server.watcher.add(appsDir);
      server.watcher.add(runtimePath);
      server.watcher.on("all", (_event, filePath) => {
        if (
          isWithin(filePath, appsDir) ||
          path.resolve(filePath) === path.resolve(runtimePath)
        ) {
          invalidateLumiModules(server);
        }
      });
    },
  };
}

function downloadDisposition(appId: string): string {
  const fallback = appId.replace(/[^A-Za-z0-9._-]/g, "_") || "app";
  const encoded = encodeURIComponent(`${appId}.dap`).replace(
    /['()*]/g,
    (character) =>
      `%${character.charCodeAt(0).toString(16).toUpperCase()}`,
  );
  return `attachment; filename="${fallback}.dap"; filename*=UTF-8''${encoded}`;
}

function lumiDownloadAssetsPlugin(): Plugin {
  return {
    name: "lumi-download-assets",
    configureServer(server) {
      server.middlewares.use(async (request, response, next) => {
        const url = new URL(request.url ?? "/", "http://localhost");
        const match = /^\/downloads\/([^/]+)\.dap$/.exec(url.pathname);
        if (!match?.[1]) {
          next();
          return;
        }
        let appId: string;
        try {
          appId = decodeURIComponent(match[1]);
        } catch {
          next();
          return;
        }
        const { publicApps } = await scanApps(appsDir);
        const app = publicApps.find(
          (candidate) =>
            candidate.id === appId || candidate.sourceDirectory === appId,
        );
        const archive = await buildDapArchive(
          appsDir,
          app?.sourceDirectory ?? appId,
        ).catch(
          () => null,
        );
        if (!archive) {
          next();
          return;
        }
        response.statusCode = 200;
        response.setHeader("Content-Type", "application/zip");
        response.setHeader("Content-Length", String(archive.length));
        response.setHeader("Content-Disposition", downloadDisposition(appId));
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
        response.end(Buffer.from(archive));
      });
    },
    async generateBundle() {
      const { publicApps } = await scanApps(appsDir);
      for (const app of publicApps) {
        const archive = await buildDapArchive(
          appsDir,
          app.sourceDirectory ?? app.id,
        );
        if (archive) {
          this.emitFile({
            type: "asset",
            fileName: `downloads/${app.id}.dap`,
            source: archive,
          });
        }
      }
      this.emitFile({
        type: "asset",
        fileName: ".nojekyll",
        source: "",
      });
    },
  };
}

export default defineConfig({
  base: "./",
  plugins: [lumiBundledAssetsPlugin(), lumiDownloadAssetsPlugin()],
  build: {
    target: "es2022",
    outDir: "dist",
    emptyOutDir: true,
  },
  worker: {
    format: "es",
    plugins: () => [lumiBundledAssetsPlugin()],
  },
});
