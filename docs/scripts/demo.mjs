// Exports the example game for the docs. Needs Godot 4.7 (`godot` on PATH, or
// GODOT_PATH) with its export templates. The docs build without it, too.

import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { gzipSync } from 'node:zlib'

const root = fileURLToPath(new URL('../..', import.meta.url))
const demo = join(root, 'docs/public/demo')
mkdirSync(demo, { recursive: true })
execFileSync(process.env.GODOT_PATH ?? 'godot', ['--headless', '--path', root, '--export-release', 'Web'], { stdio: 'inherit' })

const engine = join(demo, 'index.wasm')
if (!existsSync(engine)) throw new Error('Godot did not export the example. Are the export templates installed?')
writeFileSync(engine + '.bin', gzipSync(readFileSync(engine), { level: 9 }))
rmSync(engine) // examples/web/shell.html unpacks the other one.
