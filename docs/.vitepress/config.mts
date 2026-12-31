import { existsSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vitepress'
import { wrapLines, xenoCode } from './theme/shiki'

const local = (path: string) => fileURLToPath(new URL(path, import.meta.url))

const REPO = 'https://github.com/RKPinata/xeno-gd'
// Inline, because VitePress otherwise loads icons from another host.
const GITHUB_ICON = '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="M12 .3a12 12 0 0 0-3.800 23.400c.6.1.8-.3.8-.6v-2c-3.300.7-4-1.600-4-1.600-.6-1.400-1.400-1.800-1.400-1.800-1-.7.1-.7.1-.7 1.200 0 1.900 1.200 1.900 1.200 1 1.800 2.800 1.300 3.500 1 0-.8.4-1.300.7-1.600-2.700-.3-5.500-1.300-5.500-6 0-1.200.5-2.300 1.300-3.100-.2-.4-.6-1.600 0-3.200 0 0 1-.3 3.400 1.200a11.500 11.500 0 0 1 6 0c2.300-1.500 3.300-1.200 3.300-1.200.6 1.600.2 2.800.1 3.200.8.8 1.300 1.900 1.300 3.200 0 4.600-2.800 5.600-5.500 5.900.5.4.9 1 .9 2.200v3.300c0 .3.1.7.8.6A12 12 0 0 0 12 .3"/></svg>'

// A placeholder that scripts/relocate.mjs replaces, so that one build works
// under any path. `vitepress dev` serves from the root.
const base = process.argv.includes('build') ? '/__BASE__/' : '/'

const inline = (type: string, path: string) =>
  `data:${type};base64,${readFileSync(local(path)).toString('base64')}`

// Every page uses these three. Preloaded, they are nearly always there before the
// first text is, and theme/fonts.css covers for them when they are not.
const FONTS = [/onest-latin-wght-normal/, /bagel-fat-one-latin-400-normal/, /martian-mono-latin-wdth-normal/]

export default defineConfig({
  title: 'xeno',
  description: 'An addon for Godot 4.5+. Say once what a health bar, a label, or a menu shows, and xeno keeps it up to date. It is easier to write than signals, harder to get wrong, and about as fast.',
  lang: 'en',
  base,
  srcExclude: ['README.md'],
  lastUpdated: false,
  // theme/preload.ts does this instead, for every page.
  router: { prefetchLinks: false },
  head: [
    // Inline, so that they do not depend on the page's own path. The PNG is for
    // browsers that do not take an SVG.
    ['link', { rel: 'icon', type: 'image/png', sizes: '32x32', href: inline('image/png', '../public/icon-32.png') }],
    ['link', { rel: 'icon', type: 'image/svg+xml', sizes: 'any', href: inline('image/svg+xml', '../public/icon.svg') }],
    ['link', { rel: 'apple-touch-icon', href: `${base}apple-touch-icon.png` }],
    ['meta', { name: 'claude:search', content: 'Documentation for xeno, an addon that keeps Godot 4 nodes in sync with game state, written in GDScript on a native core. The home page shows a health bar in plain Godot and with xeno, and steps through what one hit on an enemy does, in the code and in the picture. To install it, give a coding agent the line on the home page. Guides, recipes, an API reference, live diagrams and a small example game.' }],
    ['meta', { name: 'theme-color', content: '#d7f04a' }],
  ],
  transformHead: ({ assets }) => FONTS.map((name) => {
    const href = assets.find((file) => name.test(file) && file.endsWith('.woff2'))
    if (!href) throw new Error(`There is no font ${name} to preload.`)
    return ['link', { rel: 'preload', href, as: 'font', type: 'font/woff2', crossorigin: '' }]
  }),
  markdown: {
    theme: xenoCode,
    codeTransformers: [wrapLines],
  },
  themeConfig: {
    // The logo spells the name, so there is no title beside it.
    logo: { light: '/wordmark.svg', dark: '/wordmark-dark.svg', alt: 'xeno' },
    siteTitle: false,
    nav: [
      { text: 'Guide', link: '/guide/introduction', activeMatch: '^/guide/' },
      { text: 'API', link: '/reference/api', activeMatch: '^/reference/' },
      { text: 'Example', link: '/examples' },
    ],
    sidebar: [
      {
        text: 'Getting Started',
        items: [
          { text: 'Introduction', link: '/guide/introduction' },
          { text: 'Quick Start', link: '/guide/getting-started' },
          { text: 'Example Game', link: '/examples' },
        ],
      },
      {
        text: 'Essentials',
        items: [
          { text: 'State', link: '/guide/state' },
          { text: 'Derived Values', link: '/guide/derived' },
          { text: 'Values from Other Nodes', link: '/guide/from' },
          { text: 'Effects', link: '/guide/effect' },
          { text: 'Values and Events', link: '/guide/events' },
          { text: 'Lists', link: '/guide/lists' },
          { text: 'Lifetime and Owners', link: '/guide/lifetime' },
        ],
      },
      {
        text: 'Going Further',
        items: [
          { text: 'Recipes', link: '/guide/recipes' },
          { text: 'Scopes', link: '/guide/scopes' },
          { text: 'Batching and Tracking', link: '/guide/batching' },
          { text: 'Errors and Limits', link: '/guide/errors-and-limits' },
          { text: 'Performance', link: '/guide/performance' },
          { text: 'How It Works', link: '/guide/how-it-works' },
        ],
      },
      {
        text: 'Reference',
        items: [
          { text: 'API', link: '/reference/api' },
          { text: 'Coming from Vue', link: '/guide/from-vue' },
        ],
      },
    ],
    outline: { level: [2, 3] },
    search: { provider: 'local' },
    socialLinks: [{ icon: { svg: GITHUB_ICON }, link: REPO, ariaLabel: 'GitHub' }],
    editLink: { pattern: `${REPO}/edit/main/docs/:path`, text: 'Edit this page' },
    footer: {
      message: 'Released under the MIT license.',
    },
  },
  vite: {
    build: { chunkSizeWarningLimit: 1500 },
    // `npm run demo` exports the example game. Without it, the page shows a recording.
    define: { __HAS_DEMO__: existsSync(local('../public/demo/index.pck')) },
  },
})
