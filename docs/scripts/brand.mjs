// Draws every brand asset from one set of shapes, so that the logo, the README
// images and the docs cannot drift apart. Run with `npm run brand`.
//
// Text is converted to outlines, because images on GitHub cannot load fonts.

import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { Resvg } from '@resvg/resvg-js'
import opentype from 'opentype.js'
import wawoff2 from 'wawoff2'

const require = createRequire(import.meta.url)
const DOCS = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const PUBLIC = resolve(DOCS, 'public')
const GITHUB = resolve(DOCS, '../.github/assets')
const KIT = resolve(DOCS, 'brand')

const INK = '#10231f'
const ACID = '#d7f04a'
const CORAL = '#ff6a4d'
const CREAM = '#eef4e2'

const font = async (family, weight) => {
  const path = require.resolve(`@fontsource/${family}/files/${family}-latin-${weight}-normal.woff2`)
  const data = await wawoff2.decompress(readFileSync(path))
  return opentype.parse(data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength))
}
const DISPLAY = await font('bagel-fat-one', 400)
const TEXT = await font('familjen-grotesk', 600)
const MONO = await font('martian-mono', 500)

const text = (string, x, y, size, fill, face, anchor = 'start') => {
  const width = face.getAdvanceWidth(string, size)
  const left = anchor === 'middle' ? x - width / 2 : anchor === 'end' ? x - width : x
  return `<path fill="${fill}" d="${face.getPath(string, left, y, size).toPathData(1)}"/>`
}

// --- the mark: an X with alien eyes ------------------------------------------

const EYE = 'M10.500 14C18 13.500 25 19 26 28C18 28.500 11 23 10.500 14Z'
const mark = (skin, eyes) => `
  <path d="M14 14L50 50M50 14L14 50" stroke="${skin}" stroke-width="21" stroke-linecap="round"/>
  <path fill="${eyes}" d="${EYE}"/><path fill="${eyes}" transform="matrix(-1 0 0 1 64 0)" d="${EYE}"/>`

const svg = (width, height, body, title = 'xeno') =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}" fill="none" role="img" aria-label="${title}">${body}\n</svg>\n`

// The mark is the x of the name, standing on the same line as the other letters.
const wordmark = (skin, eyes, letters) => `${mark(skin, eyes)}
  ${text('eno', 61, 60, 74, letters, DISPLAY)}`

const write = (dir, name, content) => {
  mkdirSync(dir, { recursive: true })
  writeFileSync(resolve(dir, name), content)
}

const png = (image, width) => new Resvg(image, { fitTo: { mode: 'width', value: width } }).render().asPng()

write(PUBLIC, 'mark.svg', svg(64, 64, mark(INK, ACID)))
write(PUBLIC, 'mark-dark.svg', svg(64, 64, mark(ACID, INK)))
// The favicon: the mark on its own ground, so that it shows on any tab. Phones
// round the corners of theirs.
const icon = (radius, scale) => svg(64, 64, `<rect width="64" height="64" rx="${radius}" fill="${INK}"/><g transform="translate(${32 - 32 * scale} ${32 - 32 * scale}) scale(${scale})">${mark(ACID, INK)}</g>`)
write(PUBLIC, 'icon.svg', icon(14, 0.8))
write(PUBLIC, 'icon-32.png', png(icon(14, 0.8), 32))
write(PUBLIC, 'apple-touch-icon.png', png(icon(0, 0.7), 180))
write(PUBLIC, 'wordmark.svg', svg(184, 64, wordmark(INK, ACID, INK)))
write(PUBLIC, 'wordmark-dark.svg', svg(184, 64, wordmark(ACID, INK, CREAM)))


// --- diagrams ----------------------------------------------------------------
// One shape per kind of node, everywhere: circle = ref, square = computed,
// hexagon = effect. The shape carries the meaning, so colour never has to.

const hexagon = (r) => Array.from({ length: 6 }, (_, i) => {
  const angle = (Math.PI / 3) * i
  return `${(r * Math.cos(angle)).toFixed(1)} ${(r * Math.sin(angle)).toFixed(1)}`
}).join('L')
const SHAPES = {
  ref: (r) => `<circle r="${r}"/>`,
  computed: (r) => `<rect x="${-r * 0.92}" y="${-r * 0.92}" width="${r * 1.84}" height="${r * 1.84}" rx="${r * 0.4}"/>`,
  effect: (r) => `<path d="M${hexagon(r * 1.12)}Z" stroke-linejoin="round"/>`,
}
const node = (kind, x, y, r, fill, stroke) =>
  `<g transform="translate(${x} ${y})" fill="${fill}" stroke="${stroke}" stroke-width="${r * 0.24}">${SHAPES[kind](r)}</g>`

// A change travelling along the edges: a short dash that moves down each path,
// starting `at` seconds into a shared cycle. Still where motion is unwelcome.
const CYCLE = 4
const pulses = (edges, color, width) => ({
  style: `
  <style>
    .p{stroke-dasharray:22 2000;stroke-dashoffset:24;opacity:0}
    @media (prefers-reduced-motion:no-preference){${edges.map((edge, i) => `
      .p${i}{animation:p${i} ${CYCLE}s linear infinite}
      @keyframes p${i}{0%,${(edge.at / CYCLE) * 100}%{stroke-dashoffset:24;opacity:1}${((edge.at + edge.time) / CYCLE) * 100}%{stroke-dashoffset:${-edge.length};opacity:1}${((edge.at + edge.time) / CYCLE) * 100 + 0.1}%,100%{stroke-dashoffset:${-edge.length};opacity:0}}`).join('')}
    }
  </style>`,
  paths: edges.map((edge, i) =>
    `<path class="p p${i}" d="${edge.d}" stroke="${color}" stroke-width="${width}" stroke-linecap="round"/>`).join(''),
})

// A value goes in, X sits in the middle, the screen follows.
const banner = (width, height, ink, ground, eyes, letters) => {
  const [x, y] = [width - 356, height / 2]
  const [from, to] = [x - 236, x + 236]
  const move = pulses([
    { d: `M${from} ${y}H${x}`, length: 236, at: 0.4, time: 0.7 },
    { d: `M${x} ${y}H${to}`, length: 236, at: 1.1, time: 0.7 },
  ], CORAL, 11)
  return svg(width, height, `${move.style}
  <rect width="${width}" height="${height}" fill="${ground}"/>
  <path d="M${from} ${y}H${to}" stroke="${ink}" stroke-width="7"/>
  ${move.paths}
  <g transform="translate(${x - 142} ${y - 142}) scale(4.440)">${mark(ink, eyes)}</g>
  ${node('ref', from, y, 38, CORAL, ink)}${node('effect', to, y, 38, ground, ink)}
  ${text('health', from, y + 84, 18, ink, MONO, 'middle')}${text('$Bar', to, y + 84, 18, ink, MONO, 'middle')}
  <g transform="translate(70 ${y - 128}) scale(2.700)">${wordmark(ink, eyes, letters)}</g>
  ${text('Fine-grained reactivity for Godot 4', 80, y + 96, 31, ink, TEXT)}`,
  'xeno: fine-grained reactivity for Godot 4')
}
write(GITHUB, 'banner.svg', banner(1280, 440, INK, ACID, ACID, INK))
write(GITHUB, 'banner-dark.svg', banner(1280, 440, ACID, INK, INK, CREAM))
write(GITHUB, 'social-preview.svg', banner(1280, 640, INK, ACID, ACID, INK))

// --- the kit -----------------------------------------------------------------
// Every logo in one folder, for use elsewhere, as SVG and as a large PNG.

for (const [dir, name, width] of [
  [PUBLIC, 'wordmark', 1840], [PUBLIC, 'wordmark-dark', 1840],
  [PUBLIC, 'mark', 1024], [PUBLIC, 'mark-dark', 1024], [PUBLIC, 'icon', 1024],
  [GITHUB, 'banner', 2560], [GITHUB, 'banner-dark', 2560],
  [GITHUB, 'social-preview', 1280], // The size GitHub asks for.
]) {
  const image = readFileSync(resolve(dir, `${name}.svg`), 'utf8')
  write(KIT, `${name}.svg`, image)
  write(KIT, `${name}.png`, png(image, width))
}
