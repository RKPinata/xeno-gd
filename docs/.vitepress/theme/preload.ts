// Has the next page ready before it is asked for. VitePress only fetches the
// pages whose links are in view, so a phone, where the sidebar is closed, or a
// quick click still waits. The whole site is small enough to fetch when the
// browser is idle, and the page behind a link that is pointed at comes first.
//
// It uses modulepreload rather than prefetch, because a preloaded module stays
// with the page and does not expire with the HTTP cache.

// The same function that the router finds pages with.
import { pathToFile } from 'vitepress/dist/client/app/utils.js'

const asked = new Set<string>()
const preload = (file: string | null, priority: 'high' | 'low') => new Promise<unknown>((done) => {
  if (!file || asked.has(file)) return done(undefined)
  asked.add(file)
  const link = document.createElement('link')
  link.rel = 'modulepreload'
  link.href = file
  link.fetchPriority = priority
  link.onload = link.onerror = done
  document.head.append(link)
})

const onIntent = (event: Event) => {
  const link = event.target instanceof Element && event.target.closest('a')
  if (!link || link.target || link.origin !== location.origin || link.pathname === location.pathname) return
  preload(pathToFile(link.pathname), 'high')
}

export function preloadPages(base: string, links: string[]) {
  // In development, pages are compiled when they are asked for.
  if (!import.meta.env.PROD) return
  for (const type of ['pointerover', 'touchstart', 'focusin']) document.addEventListener(type, onIntent, { passive: true })

  const { connection } = navigator as { connection?: { saveData: boolean; effectiveType: string } }
  if (connection && (connection.saveData || /2g/.test(connection.effectiveType))) return
  const whenIdle = window.requestIdleCallback ?? ((run: () => void) => setTimeout(run, 200))
  // Two at a time, so that a click never waits behind the whole site.
  const queue = [...links]
  const next = async () => {
    while (queue.length > 0) await preload(pathToFile(base + queue.shift()!.slice(1)), 'low')
  }
  const all = () => whenIdle(() => { next(); next() })
  if (document.readyState === 'complete') all()
  else addEventListener('load', all, { once: true })
}
