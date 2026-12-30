<script setup lang="ts">
import { useData, useRouter, withBase } from 'vitepress'
import { onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import type { createMachine, Part, Report } from './machine'
import Gdscript from './Gdscript.vue'

const DAMAGE = 25
const { isDark } = useData()
const canvas = ref<HTMLCanvasElement>()
const track = ref<HTMLElement>()
const state = ref<'loading' | 'ready' | 'flat'>('loading')
const report = ref<Report>({ health: 100, dead: false, freed: false, runs: { health: 0, is_dead: 0, bar: 0, enemy: 0 } })
const places = reactive<Record<string, [number, number]>>({})
const lit = reactive<Record<string, boolean>>({})
let machine: ReturnType<typeof createMachine> | undefined
const dragging = ref(false)
const touched = ref(false)

// Lines of code light up when the library runs them.
const timers: Record<string, ReturnType<typeof setTimeout>> = {}
const flash = (line: string) => {
  lit[line] = true
  clearTimeout(timers[line])
  timers[line] = setTimeout(() => { lit[line] = false }, 450)
}
const onReport = (next: Report) => {
  for (const part of ['health', 'is_dead', 'bar', 'enemy'] as Part[]) {
    if (next.runs[part] !== report.value.runs[part]) flash(part)
  }
  report.value = next
}

/** Where the machine goes: beside the words, or below them on narrow screens. */
const frame = (): [number, number, number, number] => {
  const { clientWidth: wide, clientHeight: high } = canvas.value!
  if (wide < 860) return [16, high * 0.56, wide - 16, high - 64]
  const words = track.value!.querySelector('.words')!.getBoundingClientRect()
  return [words.right + 40, high * 0.17, Math.min(wide - 28, words.left + 1300), high * 0.86]
}

let onScroll = () => {}
let watcher: IntersectionObserver | undefined
let gone = false
const router = useRouter()
// The scene is a lot of work, so it gives way to the page: it starts when the
// browser is idle, and stops as soon as the reader leaves.
const idle = () => new Promise<void>((done) => { window.requestIdleCallback ? requestIdleCallback(() => done(), { timeout: 1000 }) : setTimeout(done, 100) })
const leave = () => {
  gone = true
  watcher?.disconnect()
  machine?.run(false)
}
onMounted(async () => {
  router.onBeforeRouteChange = leave
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches
  try {
    // The cube has words on it.
    const [{ createMachine }] = await Promise.all([import('./machine'), document.fonts.load('76px "Bagel Fat One"', 'false')])
    await idle()
    if (gone) return
    machine = createMachine({ canvas: canvas.value!, still, frame, onReport, onPlace: (next) => Object.assign(places, next) })
  } catch (error) {
    // No WebGL: the page still has every word, and a slider for the ball.
    console.warn('xeno docs: the 3D view is not available.', error)
    state.value = 'flat'
    return
  }
  machine.paint(isDark.value)
  await machine.prepare()
  if (gone) return
  onScroll = () => {
    const box = track.value!.getBoundingClientRect()
    machine?.tellStory((-box.top / (box.height - innerHeight)) * 4)
  }
  addEventListener('scroll', onScroll, { passive: true })
  onScroll()
  watcher = new IntersectionObserver(([entry]) => machine?.run(entry.isIntersecting))
  watcher.observe(canvas.value!)
  state.value = 'ready'
})
watch(isDark, (dark) => machine?.paint(dark))
onBeforeUnmount(() => {
  leave()
  router.onBeforeRouteChange = undefined
  removeEventListener('scroll', onScroll)
  machine?.dispose()
})

const grab = (event: PointerEvent) => {
  dragging.value = touched.value = true
  ;(event.currentTarget as HTMLElement).setPointerCapture(event.pointerId)
}
const drag = (event: PointerEvent) => { if (dragging.value) machine?.write(machine.healthAt(event.clientY)) }
const drop = () => { dragging.value = false }
const nudge = (event: KeyboardEvent) => {
  const by = { ArrowUp: 5, ArrowRight: 5, ArrowDown: -5, ArrowLeft: -5, PageUp: 25, PageDown: -25, Home: -100, End: 100 }[event.key]
  if (!by) return
  event.preventDefault()
  machine?.write(report.value.health + by)
}
const at = (name: string) => ({ transform: places[name] ? `translate(${places[name][0]}px, ${places[name][1]}px)` : 'translate(-999px, 0)' })
const times = (count: number) => (count === 1 ? 'once' : `${count} times`)

const facts = [
  { title: 'Nothing to connect', text: 'A listener depends on whatever its latest run read. Branches that were not taken cost nothing.', link: '/guide/sync', more: 'Sync' },
  { title: 'Synchronous', text: 'Listeners have run by the time a write returns, so the next line already sees the result. Group writes with a batch.', link: '/guide/batching', more: 'Batching' },
  { title: 'Plain GDScript', text: 'No autoload, no plugin to enable, no dependencies. Copy one folder and the class X is there in every script.', link: '/guide/getting-started', more: 'Install' },
  { title: 'Tested hard', text: '261 tests, and a fuzzer that compares xeno with a reference implementation on thousands of random programs.', link: 'https://github.com/RKPinata/xeno-gd/blob/main/CONTRIBUTING.md#run-the-checks', more: 'How to run the checks' },
  { title: 'Reads like what it does', text: 'state, derived, sync, on_change. Read a line out loud, and you know what it does and when.', link: '/guide/introduction', more: 'Introduction' },
  { title: 'Know the limits', text: 'It runs on the main thread, in GDScript. It suits HUDs, menus and settings, not hundreds of entities every frame.', link: '/guide/performance', more: 'Performance' },
]
</script>

<template>
  <main class="home" :class="state">
    <div ref="track" class="track">
      <div class="stage">
        <canvas ref="canvas" aria-hidden="true" />
        <div v-if="state === 'ready'" class="labels">
          <div class="label" :style="at('health')"><p><b>health</b><span>{{ report.health }}</span></p></div>
          <div class="label" :class="{ asleep: report.freed }" :style="at('is_dead')"><p><b>is_dead</b><span>{{ report.freed ? 'nobody reads it' : `computed ${times(report.runs.is_dead)}` }}</span></p></div>
          <div class="label above" :style="at('bar')"><p><b>$Bar</b><span>ran {{ times(report.runs.bar) }}</span></p></div>
          <div class="label" :style="at('enemy')"><p><b>$Enemy</b><span>{{ report.freed ? 'freed' : `ran ${times(report.runs.enemy)}` }}</span></p></div>
          <div class="grip" :class="{ dragging, touched }" :style="at('ball')" tabindex="0" role="slider" aria-label="health" aria-orientation="vertical" aria-valuemin="0" aria-valuemax="100" :aria-valuenow="report.health"
            @pointerdown="grab" @pointermove="drag" @pointerup="drop" @pointercancel="drop" @keydown="nudge"><i /></div>
        </div>
      </div>

      <section class="panel first">
        <div class="words">
          <h1>Reactivity for Godot&nbsp;4</h1>
          <p>Change a value, and what depends on it follows. Keep nodes in sync with your game's state, without setters and signals in between. In plain GDScript.</p>
          <div class="links">
            <a class="button" :href="withBase('/guide/getting-started.html')">Get started</a>
            <a class="button line" :href="withBase('/guide/introduction.html')">Read the guide</a>
          </div>
          <p class="hint">
            <template v-if="state === 'ready'">This is a working graph. Drag the ball, or <button type="button" @click="report.dead ? machine?.write(100) : machine?.hit(DAMAGE)">{{ report.dead ? 'revive the X' : `hit the X for ${DAMAGE}` }}</button>.</template>
            <template v-else>Godot 4.5 or later. MIT licence.</template>
          </p>
        </div>
      </section>

      <section class="panel">
        <div class="words">
          <h2>State holds a value</h2>
          <p>The ball is <code>health</code>. Drag it, and every write sends word to what has read it, and to nothing else.</p>
          <Gdscript :lines="[{ code: '# state.gd' }, { id: 'health', code: 'var health := X.state(100)' }]" :lit="lit" />
          <a :href="withBase('/guide/state.html')">State</a>
        </div>
      </section>

      <section class="panel">
        <div class="words">
          <h2>Derived values answer a question</h2>
          <p>Is it dead? The cube works it out again whenever <code>health</code> changes. As long as the answer stays the same, nothing after it runs. Drag the ball to the bottom to turn it over.</p>
          <Gdscript :lines="[{ code: '# state.gd' }, { id: 'is_dead', code: 'var is_dead := X.derived(\n\tfunc(): return health.value <= 0)' }]" :lit="lit" />
          <a :href="withBase('/guide/derived.html')">Derived values</a>
        </div>
      </section>

      <section class="panel">
        <div class="words">
          <h2>Listeners do something about it</h2>
          <p>The bar stays in sync with <code>health</code>, at every step of the ball. The enemy waits for one answer to change, so it runs far less often.</p>
          <Gdscript :lines="[{ code: '# health_bar.gd' }, { id: 'bar', code: 'X.sync(func():\n\tvalue = state.health.value)' }, { code: '# enemy.gd' }, { id: 'enemy', code: 'X.on_change(state.is_dead, func(dead):\n\tfall(dead))' }]" :lit="lit" />
          <a :href="withBase('/guide/sync.html')">Sync</a>
        </div>
      </section>

      <section class="panel">
        <div class="words">
          <h2>Free the node, and it stops listening</h2>
          <p>Every listener has an owner. Free the enemy and its listener goes with it. The state and the bar carry on. Now nobody reads <code>is_dead</code>, so that is no longer computed either.</p>
          <Gdscript :lines="[{ code: report.freed ? 'add_child(EnemyScene.instantiate())' : '$Enemy.queue_free()' }]" :lit="lit" />
          <div v-if="state === 'ready'" class="links"><button type="button" class="button" @click="report.freed ? machine?.add() : machine?.free()">{{ report.freed ? 'Add it back' : 'Free the enemy' }}</button></div>
          <a :href="withBase('/guide/lifetime.html')">Lifetime and owners</a>
        </div>
      </section>
    </div>

    <section class="facts">
      <div v-for="fact in facts" :key="fact.title">
        <h2>{{ fact.title }}</h2>
        <p>{{ fact.text }}</p>
        <a :href="fact.link.startsWith('/') ? withBase(fact.link + '.html') : fact.link">{{ fact.more }}</a>
      </div>
    </section>

    <section class="play">
      <div>
        <h2>See it in a game</h2>
        <p>The repository has a small shooting gallery that draws its own reactive graph while you play. Edges appear and disappear as effects start and stop reading things.</p>
        <a class="button" :href="withBase('/examples.html')">See the example</a>
      </div>
      <img :src="withBase('/example.webp')" alt="The example game: X-shaped enemies on the left, the live graph of refs, computed values and effects on the right" width="1200" height="675" loading="lazy">
    </section>
  </main>
</template>

<style scoped>
.home { --ground: var(--x-acid); --on: var(--x-ink); --code: var(--x-ink); color: var(--on); background: var(--ground); }
.dark .home { --ground: #0c1b18; --on: #eef4e2; --code: #18302b; }
h1, h2 { font-family: var(--x-font-display); font-weight: 400; text-wrap: balance; }
.dark h1, .dark h2 { color: var(--x-acid); }
a:not(.button) { font-weight: 700; text-decoration: underline; text-decoration-thickness: 2px; text-underline-offset: 5px; }
a:not(.button):hover { text-decoration-color: var(--x-signal); }
:is(a, button, .grip):focus-visible { outline: 3px solid var(--x-signal); outline-offset: 4px; border-radius: 10px; }
.grip:focus-visible { border-radius: 50%; outline-offset: -6px; }

.track { position: relative; margin-top: calc(var(--vp-nav-height) * -1); }
.stage { position: sticky; top: 0; height: 100vh; height: 100svh; margin-bottom: -100vh; margin-bottom: -100svh; overflow: hidden; }
canvas { display: block; width: 100%; height: 100%; opacity: 0; transition: opacity 0.6s; }
.ready canvas { opacity: 1; }

.panel { position: relative; min-height: 100vh; min-height: 100svh; display: grid; align-items: center; padding-inline: max(24px, calc((100vw - 1240px) / 2)); pointer-events: none; }
.panel > .words { pointer-events: auto; }
.words { width: min(460px, 100%); }
.words p { margin-top: 18px; font-size: 19px; line-height: 1.5; text-wrap: pretty; }
.words > a { display: inline-block; margin-top: 18px; }
.words :deep(p code) { font-size: 0.86em; font-weight: 600; font-family: var(--vp-font-family-mono); }
h1 { font-size: clamp(52px, 6.4vw, 84px); line-height: 0.93; }
.first .words { width: min(500px, 100%); }
.panel h2 { font-size: clamp(40px, 4.6vw, 60px); line-height: 0.96; }
.links { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 26px; }
.button { display: inline-grid; place-items: center; min-height: 52px; padding: 0 26px; border-radius: 26px; border: 3px solid var(--on); background: var(--on); color: var(--ground); font-weight: 700; font-size: 17px; transition: transform 0.15s; }
.dark .button { border-color: var(--x-acid); background: var(--x-acid); color: var(--x-ink); }
.button.line { background: transparent; color: var(--on); }
.dark .button.line { background: transparent; color: var(--x-acid); }
.button:hover { transform: translateY(-3px); }
.button:active { transform: translateY(1px) scale(0.98); }
.words .hint { font-size: 16px; min-height: 48px; }
.hint button { font: inherit; font-weight: 700; text-decoration: underline; text-decoration-thickness: 2px; text-underline-offset: 4px; }

.label { position: absolute; left: 0; top: 0; width: 0; pointer-events: none; font: 500 12.5px/1.45 var(--vp-font-family-mono); font-stretch: 80%; }
.label p { display: grid; justify-items: center; width: max-content; transform: translate(-50%, 4px); }
.label.above p { transform: translate(-50%, -100%); }
.label b { font-weight: 700; font-size: 14.5px; }
.label.asleep { opacity: 0.55; }
.grip { position: absolute; left: -36px; top: -36px; width: 72px; height: 72px; border-radius: 50%; cursor: grab; touch-action: none; }
.grip.dragging { cursor: grabbing; }
.grip i { position: absolute; inset: 0; border-radius: 50%; border: 3px solid var(--x-signal); animation: ring 2.2s ease-out infinite; }
.grip.touched i { display: none; }
@keyframes ring { 0% { transform: scale(0.75); opacity: 0.9; } 80%, 100% { transform: scale(1.5); opacity: 0; } }

.facts, .play { padding-inline: max(24px, calc((100vw - 1240px) / 2)); }
.facts { background: var(--vp-c-bg); color: var(--vp-c-text-1); display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 300px), 1fr)); gap: 48px 56px; padding-block: clamp(64px, 9vw, 120px); position: relative; }
.facts h2 { font-size: 28px; line-height: 1.05; }
.facts p { margin: 10px 0 12px; line-height: 1.55; color: var(--vp-c-text-2); }
.play { display: grid; grid-template-columns: minmax(0, 2fr) minmax(0, 3fr); gap: 32px 64px; align-items: center; background: var(--x-ink); color: #eef4e2; padding-block: clamp(56px, 8vw, 104px); position: relative; }
.play h2 { color: var(--x-acid); }
.dark .play { background: var(--x-acid); color: var(--x-ink); }
.dark .play h2 { color: var(--x-ink); }
.play h2 { font-size: clamp(38px, 4.4vw, 58px); line-height: 0.96; }
.play p { margin: 18px 0 26px; font-size: 18px; line-height: 1.5; }
.play .button { background: var(--x-signal); border-color: var(--x-signal); color: var(--x-ink); }
.play img { border-radius: 18px; width: 100%; height: auto; }

/* Without WebGL the words stand on their own. */
.flat .stage { display: none; }
.flat .panel { min-height: 0; padding-block: 48px; }
.flat .panel.first { padding-top: calc(var(--vp-nav-height) + 64px); }
.flat .words { width: min(640px, 100%); }

@media (max-width: 859px) {
  .panel { align-items: start; padding-top: calc(var(--vp-nav-height) + 20px); }
  .panel h2 { font-size: 36px; }
  h1 { font-size: 50px; }
  .words p { font-size: 17px; margin-top: 12px; }
  .links { margin-top: 18px; }
  .button { min-height: 46px; padding: 0 20px; font-size: 16px; }
  .panel:not(.first) .words { background: var(--ground); border-radius: 20px; }
  .play { grid-template-columns: minmax(0, 1fr); }
  .label { font-size: 11px; }
  .label b { font-size: 12.5px; }
}
@media (prefers-reduced-motion: reduce) { .grip i { animation: none; } .button, canvas { transition: none; } }
</style>
