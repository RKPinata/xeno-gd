// Makes the built site independent of where it is served from: a domain, a
// GitHub Pages subfolder or a Claude artifact, whose path is not known
// beforehand. VitePress needs its base path at build time, so the build uses a
// placeholder. Here HTML gets relative URLs, and scripts a base worked out when
// the page loads.

import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { join, relative, sep } from 'node:path'
import { fileURLToPath } from 'node:url'
import { parse } from 'acorn'
import { full } from 'acorn-walk'
import MagicString from 'magic-string'

const BASE = '/__BASE__/'
const DIST = fileURLToPath(new URL('../.vitepress/dist', import.meta.url))

const relocateScript = (code) => {
  const output = new MagicString(code)
  full(parse(code, { ecmaVersion: 'latest', sourceType: 'module' }), (node) => {
    if (node.type === 'Literal' && typeof node.value === 'string' && node.value.includes(BASE)) {
      const parts = node.value.split(BASE).map((part) => JSON.stringify(part))
      output.overwrite(node.start, node.end, `(${parts.join('+__BASE__+')})`)
    } else if (node.type === 'TemplateElement' && node.value.raw.includes(BASE)) {
      output.overwrite(node.start, node.end, node.value.raw.replaceAll(BASE, '${__BASE__}'))
    }
  })
  return output.toString()
}

const relocatePage = (html, up) => {
  const base = `<script>__BASE__=new URL('${up}',document.baseURI).pathname</script>`
  return html
    .replace(/(<head>)/, `$1\n    ${base}`)
    .replace(/__VP_SITE_DATA__=JSON\.parse\(("(?:[^"\\]|\\.)*")\)/, (_, json) =>
      `__VP_SITE_DATA__=JSON.parse(${json});__VP_SITE_DATA__.base=__BASE__`)
    .replace(/((?:href|src|poster|content)=")\/__BASE__\//g, `$1${up}`)
}

const left = []
for (const entry of readdirSync(DIST, { recursive: true, withFileTypes: true })) {
  const path = join(entry.parentPath, entry.name)
  if (!entry.isFile() || !/\.(html|js|css|json)$/.test(path)) continue
  let text = readFileSync(path, 'utf8')
  if (!text.includes(BASE)) continue
  if (path.endsWith('.html')) {
    const depth = relative(DIST, path).split(sep).length - 1
    // Servers show 404.html in place of pages at any depth, so it alone has to be
    // told where the site is.
    const fixed = entry.name === '404.html' && process.env.DOCS_BASE
    text = relocatePage(text, fixed || '../'.repeat(depth) || './')
    text = text.replace(/("base\\":\\")\/__BASE__\//, '$1/')
  } else if (path.endsWith('.js')) {
    text = relocateScript(text)
  } else {
    text = text.replaceAll(BASE, '../') // Style sheets live in assets/.
  }
  if (text.includes(BASE)) left.push(relative(DIST, path))
  writeFileSync(path, text)
}
if (left.length > 0) {
  console.error(`relocate: the placeholder is still in ${left.join(', ')}`)
  process.exit(1)
}
console.log('relocate: the build works under any path')
