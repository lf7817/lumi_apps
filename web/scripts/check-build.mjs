import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const projectRoot = fileURLToPath(new URL('..', import.meta.url))
const distDir = path.join(projectRoot, 'dist')
const manifestPath = path.join(distDir, '.vite', 'manifest.json')
const manifest = JSON.parse(await readFile(manifestPath, 'utf8'))

const rootHtml = await readFile(path.join(distDir, 'index.html'), 'utf8')
for (const shell of ['404.html', 'simulator/index.html', 'parking/index.html']) {
  assert.equal(
    await readFile(path.join(distDir, shell), 'utf8'),
    rootHtml,
    `${shell} must use the same SPA document`,
  )
}

assert.match(rootHtml, /\/lumi_apps\/assets\//)
assert.match(rootHtml, /Content-Security-Policy/)
assert.match(rootHtml, /wasm-unsafe-eval/)
assert.doesNotMatch(rootHtml, /\/src\/main\.tsx/)

assert.equal(
  await readFile(path.join(distDir, '.nojekyll'), 'utf8'),
  '',
)
for (const appId of [
  'lf7817.2048',
  'lf7817.boxoban',
  'lf7817.magic-tower-classic',
  'lf7817.parking',
  'lf7817.weather',
]) {
  await readFile(path.join(distDir, 'downloads', `${appId}.dap`))
}

function staticClosure(manifestKey) {
  const seen = new Set()
  const pending = [manifestKey]
  while (pending.length > 0) {
    const key = pending.pop()
    if (!key || seen.has(key)) {
      continue
    }
    seen.add(key)
    const chunk = manifest[key]
    assert.ok(chunk, `Missing manifest chunk: ${key}`)
    for (const imported of chunk.imports ?? []) {
      pending.push(imported)
    }
  }
  return seen
}

function findChunk(fragment) {
  const key = Object.keys(manifest).find((candidate) =>
    candidate.includes(fragment),
  )
  assert.ok(key, `Missing build chunk containing ${fragment}`)
  return key
}

const entryChunks = staticClosure('index.html')
const parkingChunks = staticClosure(
  findChunk('features/parking/components/parking-page.tsx'),
)
const forbidden = (key) =>
  key.includes('features/simulator') ||
  key.includes('worker') ||
  key.endsWith('.wasm')

for (const [label, chunks] of [
  ['application entry', entryChunks],
  ['parking route', parkingChunks],
]) {
  const leaked = [...chunks].filter(forbidden)
  assert.deepEqual(
    leaked,
    [],
    `${label} statically imports simulator runtime chunks`,
  )
}

const workerChunk = Object.keys(manifest).find((key) =>
  key.includes('worker'),
)
assert.ok(workerChunk, 'The simulator worker chunk must still be emitted')

console.log('web build checks passed')
