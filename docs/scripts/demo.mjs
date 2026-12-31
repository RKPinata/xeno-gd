// Exports the example game for the docs. Needs Godot 4.7 (`godot` on PATH, or
// GODOT_PATH) with its export templates, and the core for this machine and for the web: see
// native/build.sh. The docs build without it, too.

import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { gzipSync } from 'node:zlib'

const root = fileURLToPath(new URL('../..', import.meta.url))
const demo = join(root, 'docs/public/demo')
rmSync(demo, { recursive: true, force: true })
mkdirSync(demo, { recursive: true })
execFileSync(process.env.GODOT_PATH ?? 'godot', ['--headless', '--path', root, '--export-release', 'Web'], { stdio: 'inherit' })

if (!existsSync(join(demo, 'index.wasm'))) throw new Error('Godot did not export the example. Are the export templates installed?')
if (!existsSync(join(demo, 'libxeno_core.web.wasm32.wasm'))) throw new Error('The core for the web is missing. Run native/build.sh web first.')
let size = 0
for (const name of readdirSync(demo).filter((name) => name.endsWith('.wasm'))) {
  const file = join(demo, name)
  const packed = gzipSync(readFileSync(file), { level: 9 })
  size += packed.length
  writeFileSync(file + '.bin', packed)
  rmSync(file) // examples/web/shell.html unpacks the other one.
}
console.log(`WebAssembly to download: ${(size / 1e6).toFixed(1)} MB. SIZE in examples/web/shell.html should say about that.`)
