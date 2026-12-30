<script setup lang="ts">
import { useRouter, withBase } from 'vitepress'
import { computed, onBeforeUnmount, onMounted, provide, reactive, ref, shallowRef, watch } from 'vue'
import type { createPress } from './print'
import { createLive } from './live'
import Gdscript from './Gdscript.vue'
import Level from './Level.vue'
import Specimen, { type Figure } from './Specimen.vue'
import Stage from './Stage.vue'
import Stepper from './Stepper.vue'
import { onChange, useSteps } from './steps'

const DAMAGE = 25

// --- the press: one renderer for every picture on the page ---------------------
// Without it (no WebGL, or not yet) each picture shows a flat drawing instead,
// and everything can still be touched.
const press = shallowRef<ReturnType<typeof createPress>>()
provide('press', press)
const router = useRouter()
let gone = false
// It gives way to the page: it starts when the browser is idle, and stops as
// soon as the reader leaves.
const idle = () => new Promise<void>((done) => { window.requestIdleCallback ? requestIdleCallback(() => done(), { timeout: 1000 }) : setTimeout(done, 100) })
const leave = () => {
  gone = true
  const old = press.value
  press.value = undefined
  old?.dispose()
}
onMounted(async () => {
  router.onBeforeRouteChange = leave
  try {
    const { createPress } = await import('./print')
    await idle()
    if (gone) return
    const made = createPress()
    await made.prepare()
    if (gone) made.dispose()
    else press.value = made
  } catch (error) {
    console.warn('xeno docs: the 3D view is not available.', error)
  }
})
onBeforeUnmount(() => {
  leave()
  router.onBeforeRouteChange = undefined
})

// --- the graphs: one for each picture, and each one runs ------------------------
const isDeadIn = (graph: ReturnType<typeof createLive>) => graph.derived('is_dead', () => graph.read(graph.health) <= 0)

// The script of the hero, as it is printed there and as the model runs it. Two hits
// are enough: one that stops at `is_dead`, and one that goes all the way.
const HIT = 50
const script = [
  { code: 'extends Node2D  # enemy.gd' },
  { code: 'var health := X.state(100)' },
  { code: '' },
  { code: 'func take_hit():' },
  { code: `health.value -= ${HIT}`, name: 'health', inside: true },
  { code: '' },
  { code: 'func _ready():' },
  { code: 'X.sync(func(): $Bar.value = health.value)', name: '$Bar', inside: true },
  { code: 'var is_dead := X.derived(func(): return health.value <= 0)', name: 'is_dead', inside: true },
  { code: 'X.on_change(is_dead, fall)', name: 'fall', inside: true },
  { code: '' },
  { code: 'func fall(): $Animation.play("fall")' },
]
const steps = useSteps((model) => {
  const health = model.ref('health', 100)
  model.effect('$Bar', () => model.read(health))
  const isDead = model.computed('is_dead', () => model.read(health) <= 0)
  onChange(model, 'fall', isDead)
  return health
}, (health) => health - HIT, (values) => values.is_dead)
// Pointing gives way to the step: what a step has just marked keeps its red.
const pointedAt = ref<string>()
const pointed = computed({
  get: () => (pointedAt.value && steps.marks[pointedAt.value]?.now ? undefined : pointedAt.value),
  set: (name) => { pointedAt.value = name },
})
watch(() => [steps.at.write, steps.at.step], () => { pointedAt.value = undefined })
const sentence = computed(() => {
  const step = steps.current
  if (!step) return 'Hit the enemy and follow the change in slow motion. In a game, all the steps are done before the next line of your code runs.'
  return {
    health: `\`health\` is now ${step.value}. The bar still shows ${step.before}.`,
    $Bar: `\`X.sync\` runs again, because it reads \`health\`. The bar now shows ${step.value}.`,
    is_dead: `\`is_dead\` is worked out again, because \`X.on_change\` watches it. ${step.changed ? `It is now ${step.value}.` : `It is still ${step.value}, so \`fall\` is not called.`}`,
    fall: '`is_dead` has changed, so `X.on_change` calls `fall`.',
  }[step.name]!
})

// On a small screen the picture, the code and the button only just fit. The first
// step brings all of them into view, and nothing has to be scrolled after that.
const heroBox = ref<HTMLElement>()
watch(() => steps.at.step, () => {
  const boxes = [...heroBox.value!.querySelectorAll('.stage, .script, .steps')].map((box) => box.getBoundingClientRect())
  const [top, bottom] = [Math.min(...boxes.map((box) => box.top)), Math.max(...boxes.map((box) => box.bottom))]
  const by = Math.max(0, bottom + 12 - innerHeight) || Math.min(0, top)
  if (by) scrollBy({ top: by, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' })
})

const state = createLive(100)
state.rehearse(90, 82, 71, 64)

const derived = createLive(100)
const answer = reactive({ dead: false })
const derivedDead = isDeadIn(derived)
derived.sync('body', () => { answer.dead = derived.read(derivedDead) })
derived.rehearse(88, 75, 63, 50, 38, 24, 12)

const watched = createLive(100)
const watchedDead = isDeadIn(watched)
watched.sync('$Bar', () => watched.read(watched.health))
watched.onChange('set_alarm', () => watched.read(watched.health) < 20)
watched.onChange('$GameOver', () => watched.read(watchedDead))
watched.rehearse(80, 55, 30, 12, 34, 45)
// A listener looks when it runs, and goes on looking if that was for the latest write.
const watchers = ['$Bar', 'set_alarm', '$GameOver']
const isLooking = (name: string) => watched.view.log.at(-1)!.changed.includes(name)

const life = createLive(100)
const player = reactive({ freed: false })
life.sync('$Bar', () => life.read(life.health))
const enter = () => [life.onChange('_laugh', () => life.read(life.health))]
let listeners = enter()
life.rehearse(75, 50, 75)
const free = () => {
  listeners.forEach(life.stop) // What the addon does when the owner is freed.
  listeners = []
  player.freed = true
}
const add = () => {
  listeners = enter()
  player.freed = false
}
const hurt = () => { life.write(life.view.health > 0 ? life.view.health - DAMAGE : 100) }

// --- the pictures ----------------------------------------------------------------
// The creature stands in the same place, at the same size, in every one of them.
const TURN = -0.32
const [LOOK, AWAY] = [-0.8, 2.4]
// Drawn for a column of 840 pixels. A narrower one gets the same picture, smaller,
// and a phone gets its own arrangement.
const isWide = (width: number) => width >= 560
const fit = (width: number) => Math.min(1, width / (isWide(width) ? 840 : 342))
const spot = (width: number, x: number, y: number, size: number) => ({ x: x * fit(width), y: y * fit(width), size: size * fit(width) })
const main = (width: number) => (isWide(width) ? spot(width, 222, 230, 440) : spot(width, 92, 108, 180))
const knobAt = (width: number) => (isWide(width) ? 530 : 220) * fit(width)
const watcherAt = (width: number, i: number) => (isWide(width) ? spot(width, 728, 74 + i * 164, 118) : { x: 48 + i * (width / 2 - 56), y: 320, size: 84 })
const barAt = (width: number) => (isWide(width) ? spot(width, 728, 250, 132) : { x: width - 78, y: 310, size: 96 })
const sourceAt = (width: number) => (isWide(width) ? { x: knobAt(width), y: barAt(width).y } : { x: barAt(width).x, y: 112 })
const TALL = Math.cos(0.3) // how high it looks from where print.ts stands
// The side that is turned towards you is a little lower on the page.
const ends = ({ y, size }: { y: number; size: number }, turn = TURN) => {
  const [middle, half] = [y - (turn / 8.7) * size, (size * TALL) / 2]
  return { top: middle - half, bottom: middle + half }
}
/** The side of the creature at a level: along a bar, or around its end. */
const sideAt = ({ x, size }: { x: number; size: number }, level: number) => {
  const away = Math.abs(level / 100 - 0.5) * 57
  const out = away < 10.6 ? (away + 14.9) * Math.cos(TURN) : 18 * Math.cos(TURN) + Math.sqrt(Math.max(0, 10.5 ** 2 - ((away - 18) * TALL) ** 2))
  return x + (out * size) / 57 + 5
}

const stateCast = (width: number): Figure[] => [{ ...main(width), turn: TURN, level: state.view.health / 100 }]
const derivedCast = (width: number): Figure[] => [{ ...main(width), turn: TURN, level: derived.view.health / 100, down: answer.dead, shut: answer.dead }]
const listenersCast = (width: number): Figure[] => [
  { ...main(width), turn: -TURN, level: watched.view.health / 100 },
  ...watchers.map((name, i) => ({ ...watcherAt(width, i), turn: isLooking(name) ? LOOK : AWAY, look: LOOK, runs: watched.view.runs[name] })),
]
const lifeCast = (width: number): Figure[] => [
  { ...main(width), turn: -TURN, gone: player.freed, runs: life.view.runs._laugh },
  { ...barAt(width), turn: TURN, level: life.view.health / 100 },
]
/** Where the name of a creature goes. */
const under = ({ x, y, size }: { x: number; y: number; size: number }) => ({ left: `${x}px`, top: `${y + size / 2 + 11}px` })
</script>

<template>
  <main class="home">
    <section ref="heroBox" class="hero">
      <div class="words">
        <h1>Change health. The&nbsp;bar&nbsp;updates.</h1>
        <p>xeno is a GDScript library for Godot 4.5 and later. It keeps nodes in sync with your game's state, so you don't write a setter and a signal for every value.</p>
        <p class="links">
          <a class="button" :href="withBase('/guide/getting-started.html')">Install xeno</a>
          <a :href="withBase('/guide/introduction.html')">Read the guide</a>
        </p>
      </div>
      <Gdscript v-model:pointed="pointed" class="script" :lines="script" :marks="steps.marks" />
      <Stage v-model:pointed="pointed" class="stage" :steps="steps" :label="`The enemy, with ${steps.values.health} health, and a health bar that shows ${steps.values.$Bar}`" @hit="steps.next" />
      <Stepper class="steps" :steps="steps" trigger="Hit the enemy" again="New enemy" :sentence="sentence" />
    </section>

    <section>
      <div class="words">
        <h2>State</h2>
        <p>A state holds one value. Read it and write it through <code>.value</code>. A write tells whatever has read it, and nothing else.</p>
        <p><a :href="withBase('/guide/state.html')">More on state</a></p>
      </div>
      <div class="show">
        <p class="prompt"><i class="dot" />Drag the level.</p>
        <Specimen class="plate" :cast="stateCast" label="A creature that holds its health as ink">
          <template #default="{ width }">
            <Level v-bind="ends(main(width))" :value="state.view.health" :side="sideAt(main(width), state.view.health)" :to="knobAt(width)" @write="state.write"><b class="tag">health {{ state.view.health }}</b></Level>
          </template>
        </Specimen>
        <Gdscript :log="state.view.log" :touched="state.view.touched" legend="one mark for each write" :lines="[{ code: '# enemy.gd' }, { code: 'var health := X.state(100)' }, { code: 'health.value = @', value: state.view.health, name: 'health' }]" />
      </div>
    </section>

    <section>
      <div class="words">
        <h2>Derived values</h2>
        <p>A derived value answers a question about other values. As long as the answer stays the same, nothing that depends on it runs.</p>
        <p><a :href="withBase('/guide/derived.html')">More on derived values</a></p>
      </div>
      <div class="show">
        <p class="prompt"><i class="dot" />Drag the level. The creature only cares about zero.</p>
        <Specimen class="plate" :cast="derivedCast" :label="answer.dead ? 'The creature is down' : 'The creature stands'">
          <template #default="{ width }">
            <Level v-bind="ends(main(width))" :value="derived.view.health" :side="answer.dead ? undefined : sideAt(main(width), derived.view.health)" :to="knobAt(width)" @write="derived.write"><b class="tag">health {{ derived.view.health }}</b></Level>
            <p class="name" role="status" :style="under(main(width))">is_dead <b :key="String(answer.dead)" :class="{ just: derived.view.touched }">{{ answer.dead }}</b></p>
          </template>
        </Specimen>
        <Gdscript :log="derived.view.log" :touched="derived.view.touched" legend="short mark: same answer" :lines="[{ code: '# enemy.gd' }, { code: 'var is_dead := X.derived(func(): return health.value <= 0)', name: 'is_dead' }, { code: 'health.value = @', value: derived.view.health, name: 'health' }]" />
      </div>
    </section>

    <section>
      <div class="words">
        <h2>Listeners</h2>
        <p>A listener does something with what it reads, and runs again only when that changes. There is nothing to connect. Reading is enough.</p>
        <p><a :href="withBase('/guide/sync.html')">More on sync</a> <a :href="withBase('/guide/on-change.html')">and on change</a></p>
      </div>
      <div class="show">
        <p class="prompt"><i class="dot" />Drag the level past 20, then to zero.</p>
        <Specimen class="plate crowd" :cast="listenersCast" label="Three watchers, turned away from the creature until what they read changes">
          <template #default="{ width }">
            <Level v-bind="ends(main(width), -TURN)" :value="watched.view.health" :side="sideAt(main(width), watched.view.health)" :to="knobAt(width)" @write="watched.write"><b class="tag">health {{ watched.view.health }}</b></Level>
            <p v-for="(name, i) in watchers" :key="name" class="name" :style="under(watcherAt(width, i))">{{ name }}</p>
          </template>
        </Specimen>
        <Gdscript :log="watched.view.log" :touched="watched.view.touched" legend="dot: did not run" :lines="[{ code: '# hud.gd' }, { code: 'X.sync(func(): $Bar.value = health.value)', name: '$Bar' }, { code: 'X.on_change(func(): return health.value < 20, set_alarm)', name: 'set_alarm' }, { code: 'X.on_change(is_dead, $GameOver.set_visible)', name: '$GameOver' }]" />
      </div>
    </section>

    <section>
      <div class="words">
        <h2>Lifetime</h2>
        <p>A listener belongs to a node. Free the node, and its listeners stop and their links go with it. There is nothing to disconnect.</p>
        <p><a :href="withBase('/guide/lifetime.html')">More on lifetime</a></p>
      </div>
      <div class="show">
        <p class="prompt"><button type="button" @click="player.freed ? add() : free()"><i class="dot" />{{ player.freed ? 'Add the enemy back.' : 'Free the enemy.' }}</button> <button type="button" @click="hurt"><i class="dot" />{{ life.view.health > 0 ? 'Hit the player.' : 'Heal the player.' }}</button></p>
        <Specimen class="plate crowd" :cast="lifeCast" :label="player.freed ? 'The enemy is gone, and so is its link' : 'The enemy and the bar both listen to health'">
          <template #default="{ width }">
            <svg aria-hidden="true">
              <path :class="{ cut: player.freed }" pathLength="1" :d="`M${main(width).x} ${sourceAt(width).y}H${sourceAt(width).x}`" />
              <path :d="`M${sourceAt(width).x} ${sourceAt(width).y}L${barAt(width).x} ${barAt(width).y}`" />
            </svg>
            <button type="button" class="source" tabindex="-1" :style="{ left: `${sourceAt(width).x}px`, top: `${sourceAt(width).y}px` }" @click="hurt"><b>player.health {{ life.view.health }}</b></button>
            <p class="name" :class="{ gone: player.freed }" :style="under(main(width))">$Enemy{{ player.freed ? ' was here' : '' }}</p>
            <p class="name" :style="under(barAt(width))">$Bar</p>
          </template>
        </Specimen>
        <Gdscript :log="life.view.log" :touched="life.view.touched" legend="dot: did not run" :lines="[{ code: '# enemy.gd and health_bar.gd' }, { code: 'X.on_change(player.health, _laugh)', name: '_laugh' }, { code: 'X.sync(func(): value = player.health.value)', name: '$Bar' }]" />
      </div>
    </section>

    <section>
      <div class="words">
        <h2>Install</h2>
        <p>Copy <code>addons/xeno</code> into your project. No autoload, no plugin to enable, no dependencies. Godot 4.5 or later, MIT license.</p>
        <p>It runs on the main thread, in GDScript. It suits HUDs, menus and settings, not hundreds of entities every frame.</p>
        <p class="links"><a class="button" :href="withBase('/guide/getting-started.html')">Get started</a></p>
      </div>
      <div class="show">
        <p class="prompt"><i class="dot" /><a :href="withBase('/examples.html')">Play the example game.</a> It draws its own reactive graph while you play.</p>
        <a class="game" tabindex="-1" :href="withBase('/examples.html')"><img :src="withBase('/example.webp')" alt="The example game: X-shaped enemies on the left, the live graph of states, derived values and listeners on the right" width="1200" height="675" loading="lazy"></a>
      </div>
    </section>
  </main>
</template>

<style scoped>
/* One ground, one ink. Coral is what just changed, and what to touch. */
.home { --ground: var(--x-acid); --print: var(--x-ink); --shade: var(--x-ink); --quiet: #3f5232; --edge: max(24px, calc((100vw - 1200px) / 2)); color: var(--print); background: var(--ground); font-size: 17px; line-height: 26px; overflow: clip; margin-top: calc(var(--vp-nav-height) * -1); }
.dark .home { --ground: var(--x-ink); --print: var(--x-acid); --shade: #07110f; --quiet: #a3b84a; }
section { display: grid; grid-template-columns: 300px minmax(0, 1fr); column-gap: 60px; align-items: first baseline; padding: 88px var(--edge); }
h2 { font-size: 24px; line-height: 32px; font-weight: 700; }
p { text-wrap: pretty; }
.words p { margin-top: 12px; }
.words :deep(code) { font: 600 14px var(--vp-font-family-mono); font-stretch: 80%; }
a:not(.button, .game) { font-weight: 700; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.words p:not(.links) a + a { margin-left: 16px; }
a:not(.button):hover { text-decoration-color: var(--x-signal); }
.home :deep(:is(a, button):focus-visible) { outline: 2.5px solid var(--print); outline-offset: 5px; }

/* The code on the left and what it does on the right, each on its own edge. */
.hero { grid-template: auto auto / 532px minmax(0, 1fr); gap: 28px 40px; align-items: start; align-content: center; min-height: min(100vh, 960px); padding-top: calc(var(--vp-nav-height) + 8px); padding-bottom: 32px; }
.stage { grid-area: 1 / 2 / 3 / 3; height: clamp(440px, 100vh - 256px, 526px); }
.steps { grid-area: 3 / 2; }
.script { grid-area: 2 / 1 / 4 / 2; align-self: end; }
@media (min-width: 1000px) { .script :deep(code) { white-space: pre; } }
h1 { font: 400 66px/0.94 var(--x-font-display); }
.links { display: flex; align-items: center; gap: 24px; }
.hero .words p { margin-top: 20px; }
.words p.links, .hero .words p.links { margin-top: 28px; }
.button { height: 48px; padding: 0 24px; border-radius: 24px; background: var(--print); color: var(--ground); font-weight: 700; line-height: 48px; }
/* What a step did, in the code and in the picture alike. Filled: it changed.
   Only a line around it: it was worked out again, and is the same. */
.home :deep(.mark) { display: inline-block; vertical-align: top; padding: 0 5px; margin: 0 -5px; }
.home :deep(.mark.now.changed) { background: var(--x-signal); color: var(--x-ink); }
.home :deep(.mark.now.same) { box-shadow: inset 0 0 0 2.5px var(--x-signal); }
.home :deep(.mark.pointed) { outline: 2.5px solid var(--print); outline-offset: -2.5px; }

.prompt { font-weight: 700; padding-left: 26px; text-indent: -26px; }
.prompt:has(button) { padding-left: 0; text-indent: 0; }
.prompt button { font: inherit; margin-right: 24px; }
.prompt .dot { margin-right: 10px; }
.home :deep(.dot) { display: inline-block; width: 16px; height: 16px; vertical-align: -2px; border-radius: 50%; border: 2.5px solid var(--print); background: var(--x-signal); }
.home :deep(.dot.same) { border-color: var(--x-signal); background: var(--ground); }
.plate { aspect-ratio: 840 / 500; max-height: 500px; margin: 20px 0 28px; }
.tag { position: absolute; left: 20px; padding: 0 6px; background: var(--ground); top: -12px; font: 700 14px/24px var(--vp-font-family-mono); font-stretch: 80%; white-space: nowrap; }
.name b { padding: 2px 5px; margin: 0 -5px; }
.name { position: absolute; font: 500 14px/20px var(--vp-font-family-mono); font-stretch: 80%; transform: translateX(-50%); }
.name.gone { color: var(--quiet); }
/* A link shrinks into the creature that owns it. */
.plate svg { position: absolute; inset: 0; z-index: -1; width: 100%; height: 100%; fill: none; stroke: var(--print); stroke-width: 2.5; }
.plate svg path { stroke-dasharray: 1; transition: stroke-dashoffset 0.3s ease-in; }
.plate svg path:not([pathLength]) { stroke-dasharray: none; }
.plate svg .cut { stroke-dashoffset: 1; }
.source { position: absolute; }
.source::before { content: ''; position: absolute; left: -12px; top: -12px; width: 24px; height: 24px; border-radius: 50%; border: 2.5px solid var(--print); background: var(--x-signal); }
.source::after { content: ''; position: absolute; inset: -28px; }
.source b { position: absolute; bottom: 20px; left: 0; transform: translateX(-50%); font: 700 14px/24px var(--vp-font-family-mono); font-stretch: 80%; white-space: nowrap; }
.game { display: block; margin-top: 24px; }
.game img { width: 100%; height: auto; border: 2.5px solid var(--print); }

.just { animation: just 0.9s ease-in; }
@keyframes just { 0%, 60% { background: var(--x-signal); color: var(--x-ink); } }

@media (max-width: 999px) {
  section { grid-template-columns: minmax(0, 1fr); padding-block: 56px; row-gap: 24px; }
  .hero { grid-template: none / minmax(0, 1fr); gap: 20px; }
  .hero > * { grid-area: auto; }
  .stage { order: 1; height: clamp(200px, 100svh - 576px, 440px); }
  .script { order: 2; }
  .steps { order: 3; }
  h1 { font-size: min(66px, 11vw); }
}
@media (max-width: 607px) {
  .stage { height: clamp(200px, 100svh - 588px, 300px); }
  .script :deep(.mark) { max-width: calc(100% - 23px); margin-right: 0; padding-left: 21px; text-indent: -16px; }
  .plate { aspect-ratio: auto; height: 240px; }
  .plate.crowd { height: 396px; }
  .source b { left: auto; right: -78px; transform: none; }
}
/* A short phone needs the room between the functions. */
@media (max-width: 607px) and (max-height: 700px) { .script :deep(.empty) { display: none; } }
@media (prefers-reduced-motion: reduce) { .plate svg path { transition-duration: 0s; } }
</style>
