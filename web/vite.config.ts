import path from 'node:path'
import { fileURLToPath } from 'node:url'
import babel from '@rolldown/plugin-babel'
import tailwindcss from '@tailwindcss/vite'
import { tanstackRouter } from '@tanstack/router-plugin/vite'
import react, { reactCompilerPreset } from '@vitejs/plugin-react'
import { defineConfig } from 'vitest/config'
import {
  lumiBundledAssetsPlugin,
  lumiDownloadAssetsPlugin,
  previewBasePathPlugin,
  productionCspPlugin,
  staticRouteShellsPlugin,
} from './build/lumi-assets.ts'

const projectRoot = fileURLToPath(new URL('.', import.meta.url))
const repoRoot = path.resolve(projectRoot, '..')
const appsDir = path.join(repoRoot, 'apps')
const runtimePath = path.join(repoRoot, 'tools', 'simulator_runtime.lua')
const packerPath = path.join(repoRoot, 'tools', 'pack_dap.py')
const assetPlugin = lumiBundledAssetsPlugin({ appsDir, runtimePath })

export default defineConfig(({ command }) => ({
  base: command === 'build' ? '/lumi_apps/' : '/',
  plugins: [
    tanstackRouter({
      target: 'react',
      autoCodeSplitting: true,
    }),
    react(),
    babel({ presets: [reactCompilerPreset()] }),
    tailwindcss(),
    assetPlugin,
    lumiDownloadAssetsPlugin({ appsDir, packerPath }),
    productionCspPlugin(),
    previewBasePathPlugin('/lumi_apps'),
    staticRouteShellsPlugin({
      distDir: path.join(projectRoot, 'dist'),
      routes: ['simulator', 'parking'],
    }),
  ],
  worker: {
    format: 'es',
    plugins: () => [assetPlugin],
  },
  resolve: {
    alias: {
      '@': path.resolve(projectRoot, 'src'),
    },
  },
  build: {
    target: 'es2022',
    manifest: true,
  },
  test: {
    environment: 'node',
    setupFiles: ['./src/test/setup.ts'],
    css: true,
  },
}))
