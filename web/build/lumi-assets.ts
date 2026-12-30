import { mkdir, readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import type { Plugin, ViteDevServer } from 'vite'
import { scanApps } from './apps.ts'
import { packOfficialDap } from './official-dap.ts'

const VIRTUAL_PUBLIC_APPS = 'virtual:lumi-apps'
const VIRTUAL_APP_SOURCES = 'virtual:lumi-app-sources'
const VIRTUAL_RUNTIME = 'virtual:lumi-runtime'

function resolvedId(id: string): string {
  return `\0${id}`
}

function isWithin(filePath: string, directory: string): boolean {
  const resolved = path.resolve(filePath)
  const resolvedDirectory = path.resolve(directory)
  return (
    resolved === resolvedDirectory ||
    resolved.startsWith(`${resolvedDirectory}${path.sep}`)
  )
}

function invalidateLumiModules(server: ViteDevServer): void {
  for (const id of [
    VIRTUAL_PUBLIC_APPS,
    VIRTUAL_APP_SOURCES,
    VIRTUAL_RUNTIME,
  ]) {
    const module = server.moduleGraph.getModuleById(resolvedId(id))
    if (module) {
      server.moduleGraph.invalidateModule(module)
    }
  }
  server.ws.send({ type: 'full-reload' })
}

export function lumiBundledAssetsPlugin(options: {
  appsDir: string
  runtimePath: string
}): Plugin {
  const { appsDir, runtimePath } = options

  return {
    name: 'lumi-bundled-assets',
    resolveId(id) {
      if (
        id === VIRTUAL_PUBLIC_APPS ||
        id === VIRTUAL_APP_SOURCES ||
        id === VIRTUAL_RUNTIME
      ) {
        return resolvedId(id)
      }
      return null
    },
    async load(id) {
      if (id === resolvedId(VIRTUAL_PUBLIC_APPS)) {
        const { publicApps } = await scanApps(appsDir)
        return `export const apps = ${JSON.stringify(publicApps)};`
      }
      if (id === resolvedId(VIRTUAL_APP_SOURCES)) {
        const { sources } = await scanApps(appsDir)
        return `export const appSources = ${JSON.stringify(sources)};`
      }
      if (id === resolvedId(VIRTUAL_RUNTIME)) {
        const source = await readFile(runtimePath, 'utf8')
        return `export default ${JSON.stringify(source)};`
      }
      return null
    },
    configureServer(server) {
      server.watcher.add(appsDir)
      server.watcher.add(runtimePath)
      server.watcher.on('all', (_event, filePath) => {
        if (
          isWithin(filePath, appsDir) ||
          path.resolve(filePath) === path.resolve(runtimePath)
        ) {
          invalidateLumiModules(server)
        }
      })
    },
  }
}

function downloadDisposition(appId: string): string {
  const fallback = appId.replace(/[^A-Za-z0-9._-]/g, '_') || 'app'
  const encoded = encodeURIComponent(`${appId}.dap`).replace(
    /['()*]/g,
    (character) => `%${character.charCodeAt(0).toString(16).toUpperCase()}`,
  )
  return `attachment; filename="${fallback}.dap"; filename*=UTF-8''${encoded}`
}

export function lumiDownloadAssetsPlugin(options: {
  appsDir: string
  packerPath: string
}): Plugin {
  const { appsDir, packerPath } = options

  return {
    name: 'lumi-download-assets',
    configureServer(server) {
      server.middlewares.use(async (request, response, next) => {
        const url = new URL(request.url ?? '/', 'http://localhost')
        const match = /^\/downloads\/([^/]+)\.dap$/.exec(url.pathname)
        if (!match?.[1]) {
          next()
          return
        }
        let appId: string
        try {
          appId = decodeURIComponent(match[1])
        } catch {
          next()
          return
        }
        const { publicApps } = await scanApps(appsDir)
        const app = publicApps.find(
          (candidate) =>
            candidate.id === appId || candidate.sourceDirectory === appId,
        )
        const sourceDirectory = app?.sourceDirectory ?? appId
        const packedAppId = app?.id ?? appId
        const archive = await packOfficialDap({
          appDir: path.join(appsDir, sourceDirectory),
          appId: packedAppId,
          packerPath,
        }).catch(() => null)
        if (!archive) {
          next()
          return
        }
        response.statusCode = 200
        response.setHeader('Content-Type', 'application/zip')
        response.setHeader('Content-Length', String(archive.length))
        response.setHeader('Content-Disposition', downloadDisposition(appId))
        response.setHeader('Cache-Control', 'no-store')
        response.setHeader('X-Content-Type-Options', 'nosniff')
        response.end(Buffer.from(archive))
      })
    },
    async generateBundle() {
      const { publicApps } = await scanApps(appsDir)
      for (const app of publicApps) {
        const archive = await packOfficialDap({
          appDir: path.join(
            appsDir,
            app.sourceDirectory ?? app.id,
          ),
          appId: app.id,
          packerPath,
        })
        this.emitFile({
          type: 'asset',
          fileName: `downloads/${app.id}.dap`,
          source: archive,
        })
      }
      this.emitFile({
        type: 'asset',
        fileName: '.nojekyll',
        source: '',
      })
    },
  }
}

export function staticRouteShellsPlugin(options: {
  distDir: string
  routes: string[]
}): Plugin {
  return {
    name: 'lumi-static-route-shells',
    async closeBundle() {
      const indexHtml = await readFile(
        path.join(options.distDir, 'index.html'),
        'utf8',
      )
      await writeFile(
        path.join(options.distDir, '404.html'),
        indexHtml,
        'utf8',
      )

      for (const route of options.routes) {
        const normalized = route.replace(/^\/+|\/+$/g, '')
        if (!normalized) {
          continue
        }
        const routeDir = path.join(options.distDir, normalized)
        await mkdir(routeDir, { recursive: true })
        await writeFile(path.join(routeDir, 'index.html'), indexHtml, 'utf8')
      }
    },
  }
}

const CONTENT_SECURITY_POLICY = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "font-src 'self'",
  "worker-src 'self'",
  "connect-src 'self' http: https:",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
].join('; ')

export function productionCspPlugin(): Plugin {
  return {
    name: 'lumi-production-csp',
    apply: 'build',
    transformIndexHtml() {
      return [
        {
          tag: 'meta',
          attrs: {
            'http-equiv': 'Content-Security-Policy',
            content: CONTENT_SECURITY_POLICY,
          },
          injectTo: 'head-prepend',
        },
      ]
    },
  }
}

export function previewBasePathPlugin(base: string): Plugin {
  const normalized = base.replace(/\/+$/, '')

  return {
    name: 'lumi-preview-base-path',
    configurePreviewServer(server) {
      if (!normalized || normalized === '/') {
        return
      }
      server.middlewares.use((request, _response, next) => {
        const url = request.url ?? '/'
        if (url === normalized || url.startsWith(`${normalized}/`)) {
          request.url = url.slice(normalized.length) || '/'
        }
        next()
      })
    },
  }
}
