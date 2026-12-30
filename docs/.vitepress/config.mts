import { existsSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vitepress'
import { xenoCode } from './theme/shiki'

const local = (path: string) => fileURLToPath(new URL(path, import.meta.url))

const REPO = 'https://github.com/RKPinata/xeno-gd'
// Inline, because VitePress otherwise loads icons from another host.
const GITHUB_ICON = '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="M12 .3a12 12 0 0 0-3.800 23.400c.6.1.8-.3.8-.6v-2c-3.300.7-4-1.600-4-1.600-.6-1.400-1.400-1.800-1.400-1.800-1-.7.1-.7.1-.7 1.200 0 1.900 1.200 1.900 1.200 1 1.800 2.800 1.300 3.500 1 0-.8.4-1.300.7-1.600-2.700-.3-5.500-1.300-5.500-6 0-1.200.5-2.300 1.300-3.100-.2-.4-.6-1.600 0-3.200 0 0 1-.3 3.400 1.200a11.500 11.500 0 0 1 6 0c2.300-1.500 3.300-1.200 3.300-1.200.6 1.600.2 2.800.1 3.200.8.8 1.300 1.900 1.300 3.200 0 4.600-2.800 5.600-5.500 5.900.5.4.9 1 .9 2.200v3.300c0 .3.1.7.8.6A12 12 0 0 0 12 .3"/></svg>'

// A placeholder that scripts/relocate.mjs replaces, so that one build works
// under any path. `vitepress dev` serves from the root.
const base = process.argv.includes('build') ? '/__BASE__/' : '/'

const inline = (type: string, path: string) =>
  `data:${type};base64,${readFileSync(local(path)).toString('base64')}`

export default defineConfig({
  title: 'xeno',
  description: 'Fine-grained reactivity for Godot 4. Refs, computed values and effects in pure GDScript.',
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
    ['meta', { name: 'claude:search', content: 'Documentation for xeno, a GDScript addon that brings refs, computed values and effects to Godot 4. The home page is a 3D machine to play with: drag a ball to change a value and watch what depends on it follow. Guides, recipes, an API reference, live diagrams and a small example game.' }],
    ['meta', { name: 'theme-color', content: '#d7f04a' }],
  ],
  markdown: {
    theme: xenoCode,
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
        text: 'Getting started',
        items: [
          { text: 'Introduction', link: '/guide/introduction' },
          { text: 'Install and first scene', link: '/guide/getting-started' },
          { text: 'Example game', link: '/examples' },
        ],
      },
      {
        text: 'Essentials',
        items: [
          { text: 'Refs', link: '/guide/refs' },
          { text: 'Computed values', link: '/guide/computed' },
          { text: 'Effects', link: '/guide/effects' },
          { text: 'Watchers', link: '/guide/watchers' },
          { text: 'Lifetime and owners', link: '/guide/lifetime' },
        ],
      },
      {
        text: 'Going further',
        items: [
          { text: 'Recipes', link: '/guide/recipes' },
          { text: 'Effect scopes', link: '/guide/scopes' },
          { text: 'Batching and tracking', link: '/guide/batching' },
          { text: 'Errors and limits', link: '/guide/errors-and-limits' },
          { text: 'Performance', link: '/guide/performance' },
          { text: 'How it works', link: '/guide/how-it-works' },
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
