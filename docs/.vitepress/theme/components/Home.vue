<script setup lang="ts">
import { useRouter, withBase } from 'vitepress'
import { computed, onBeforeUnmount, onMounted, provide, ref, shallowRef, watch } from 'vue'
import type { createPress } from './print'
import Controls from './Controls.vue'
import Freed from './Freed.vue'
import Gdscript from './Gdscript.vue'
import GodotDemo from './GodotDemo.vue'
import Install from './Install.vue'
import Peek from './Peek.vue'
import { PLATFORMS } from './platforms'
import Race from './Race.vue'
import Rewrite from './Rewrite.vue'
import Stage from './Stage.vue'
import Stepper from './Stepper.vue'
import Team from './Team.vue'
import { useSteps } from './steps'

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

// --- the hero ------------------------------------------------------------------
// The enemy, its bar, and the one line between them. A hit does all of it at once.
const line = [
  { code: 'func _ready():' },
  { code: 'X.effect(func(): $Bar.value = health.value)', name: '$Bar', inside: true },
]
const hero = useSteps((model) => {
  const health = model.ref('health', 100)
  model.effect('$Bar', () => model.read(health))
  return health
}, (health) => health - 25, (values) => values.health <= 0)
const heroPointed = ref<string>()
let follow: ReturnType<typeof setTimeout> | undefined
const hitHero = () => {
  clearTimeout(follow)
  heroPointed.value = undefined
  if (!hero.isDone) hero.next() // the bar has not followed the last hit yet
  hero.next()
  if (!hero.isAtStart) follow = setTimeout(hero.next, 200)
}
onBeforeUnmount(() => clearTimeout(follow))
const heroSentence = computed(() => {
  if (hero.isAtStart) return 'This line keeps the bar up to date. Hit the enemy to see it run.'
  if (hero.values.health <= 0) return 'The enemy is down, and the bar shows 0.'
  return `\`health\` is now ${hero.values.health}. The line ran again, and the bar follows.`
})

// --- how it works --------------------------------------------------------------
// The script of the enemy, as it is printed and as the model runs it. Two hits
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
  { code: 'X.effect(func(): $Bar.value = health.value)', name: '$Bar', inside: true },
  { code: 'var is_dead := X.derived(func(): return health.value <= 0)', name: 'is_dead', inside: true },
  { code: 'X.effect(func(): if is_dead.value: fall())', name: 'fall', inside: true },
  { code: '' },
  { code: 'func fall(): $Animation.play("fall")' },
]
const steps = useSteps((model) => {
  const health = model.ref('health', 100)
  model.effect('$Bar', () => model.read(health))
  const isDead = model.computed('is_dead', () => model.read(health) <= 0)
  model.effect('fall', () => model.read(isDead))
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
    $Bar: `\`X.effect\` runs again, because it reads \`health\`. The bar now shows ${step.value}.`,
    is_dead: `\`is_dead\` is computed again, because an effect reads it. ${step.changed ? `It is now ${step.value}.` : `It is still ${step.value}, so that effect does not run.`}`,
    fall: '`is_dead` has changed, so the effect that reads it runs again, and calls `fall`.',
  }[step.name]!
})

// On a small screen the picture, the code and the button only just fit. The first
// step brings all of them into view, and nothing has to be scrolled after that.
const howBox = ref<HTMLElement>()
watch(() => steps.at.step, () => {
  const boxes = [...howBox.value!.querySelectorAll('.picture, .script, .controls')].map((box) => box.getBoundingClientRect())
  const [top, bottom] = [Math.min(...boxes.map((box) => box.top)), Math.max(...boxes.map((box) => box.bottom))]
  const by = Math.max(0, bottom + 12 - innerHeight) || Math.min(0, top)
  if (by) scrollBy({ top: by, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' })
})

// The enemy at the end of the page.
const peek = ref<InstanceType<typeof Peek>>()
const missed = computed(() => { const { misses = 0 } = peek.value ?? {}; return misses === 0 ? '' : misses === 1 ? 'Missed.' : 'Missed again.' })
</script>

<template>
  <main class="home">
    <section class="hero">
      <div class="words">
        <h1>Godot UI that updates&nbsp;itself.</h1>
        <p>xeno is an addon for Godot&nbsp;4. You write once what a health bar, a label, or a menu shows, and it follows your game from then on. You no longer write a setter, a signal, and a connection for every&nbsp;value.</p>
        <Install><a :href="withBase('/guide/introduction.html')">Read the guide</a><a href="#example">See a game<span class="wide"> that uses it</span></a></Install>
      </div>
      <Stage v-model:pointed="heroPointed" class="picture" :steps="hero" :label="`The enemy, with ${hero.values.health} health, and a health bar that shows ${hero.values.$Bar}`" @hit="hitHero" />
      <Gdscript v-model:pointed="heroPointed" class="script" :lines="line" :marks="hero.marks" />
      <Controls class="controls" label="Hit the enemy" :sentence="heroSentence" :actions="[{ label: hero.isOver ? 'New enemy' : 'Hit the enemy', run: hitHero }]" />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Eleven lines you no longer&nbsp;write</h2>
        <p>In plain Godot, every value that the bar shows needs a setter, a signal, and a connection. If you forget one, the bar shows an old number, and there is no error. With xeno, the bar reads the value, and that line runs again whenever the value&nbsp;changes.</p>
      </div>
      <Rewrite class="whole" />
    </section>

    <section ref="howBox" class="paper how">
      <div class="words">
        <h2>Follow one hit, step&nbsp;by&nbsp;step</h2>
        <p><code>X.effect</code> runs your function once, and remembers which values it read. When one of them changes, it runs again. You keep no list of connections, so there is none to forget, and only what reads the changed value&nbsp;runs.</p>
        <p><a :href="withBase('/guide/effect.html')">How an effect knows when to run</a></p>
      </div>
      <Gdscript v-model:pointed="pointed" class="script" :lines="script" :marks="steps.marks" />
      <Stage v-model:pointed="pointed" class="picture" :steps="steps" :label="`The enemy, with ${steps.values.health} health, and a health bar that shows ${steps.values.$Bar}`" @hit="steps.next" />
      <Stepper class="controls" :steps="steps" trigger="Hit it again" again="New enemy" :sentence="sentence" />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Start with one scene, or&nbsp;use&nbsp;it&nbsp;everywhere</h2>
        <p>There is no plugin to enable, so you can try xeno on one health bar, and leave the rest of your project as it is. It needs Godot&nbsp;4.5 or later, and is free under the MIT&nbsp;license.</p>
        <p><a :href="withBase('/guide/introduction.html#when-to-use-xeno')">When to use xeno</a></p>
        <p><a :href="withBase('/guide/getting-started.html#where-it-runs')">Where it runs</a></p>
      </div>
      <dl class="whole">
        <div class="uses"><dt>Good for</dt><dd>Health bars and HUDs</dd><dd>Inventories and shops</dd><dd>Menus and settings</dd><dd>Stats, prices, and totals</dd></div>
        <div class="logos"><dt>Runs on</dt><dd v-for="{ name, logo } in PLATFORMS" :key="name"><svg viewBox="0 0 24 24" aria-hidden="true"><path :d="logo" /></svg>{{ name }}</dd></div>
      </dl>
    </section>

    <section id="example" class="loud">
      <div class="words">
        <h2>Watch it work in a&nbsp;game</h2>
        <p>This is a small shooting game, made in Godot with xeno. The score, the ammo, and every health bar follow the game's values. The panel on the right draws those values while you play, and lights up whatever a shot sets&nbsp;off.</p>
        <p><a :href="withBase('/examples.html')">How the game is built</a></p>
      </div>
      <div class="whole"><GodotDemo /></div>
    </section>

    <section class="paper row">
      <div class="words">
        <h2>Change one item. One&nbsp;node&nbsp;updates.</h2>
        <p>You could build all the nodes again whenever a list changes. But then they lose their focus, and a list of 500 takes 46&nbsp;ms. Instead, <code>X.each</code> keeps one node for each item, in the order of your list. Removing an item takes 1&nbsp;ms.</p>
        <p><a :href="withBase('/guide/lists.html')">More on lists</a></p>
      </div>
      <Team />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Free the bar. Its&nbsp;effect&nbsp;stops.</h2>
        <p>What happens to an <code>X.effect</code> when its bar is freed? It belongs to the node that made it, so it stops too, and never writes to a bar that is gone. You don't have to disconnect anything.</p>
        <p><a :href="withBase('/guide/lifetime.html')">More on lifetime</a></p>
      </div>
      <Freed />
    </section>

    <section class="paper">
      <div class="words">
        <h2>The editor knows the&nbsp;type</h2>
        <p>A state that starts as a number, text, a vector, or a color keeps that type. Write its class down, and the editor finds a wrong value or a forgotten <code>.value</code> before the game&nbsp;runs.</p>
        <p><a :href="withBase('/guide/state.html#give-the-value-a-type')">More on types</a></p>
      </div>
      <Gdscript class="whole types" :lines="[
        { code: 'var place: ReactiveVector2 = X.state(Vector2.ZERO)' },
        { code: '' },
        { code: 'func _ready():' },
        { code: 'place.value = &quot;x&quot;', inside: true, error: 'Cannot assign a value of type &quot;String&quot; as &quot;Vector2&quot;.' },
        { code: '' },
        { code: 'place += Vector2.ONE', inside: true, error: 'Invalid operands &quot;ReactiveVector2&quot; and &quot;Vector2&quot; for assignment operator.' },
      ]" />
    </section>

    <section class="loud speed">
      <Race>
        <p>A HUD shows 100 values, and one of them changes. In plain Godot, you could refresh the whole HUD with one signal. That is little code, but it writes all 100 labels for one new value. With xeno, only the label that reads the value is updated, as fast as if you had connected it&nbsp;yourself.</p>
      </Race>
      <p class="small">This is with 100 labels. A signal for each label takes 0.7&nbsp;µs too, but then you write and connect all of them. <a :href="withBase('/guide/performance.html')">How it was measured</a></p>
    </section>

    <section class="end">
      <div class="words">
        <h2>Put xeno in your game</h2>
        <Install><a :href="withBase('/guide/getting-started.html')">Build a first scene</a></Install>
      </div>
      <div>
        <p class="last"><button type="button" @click="peek?.hit()">Hit the enemy</button> <span role="status">{{ missed }}</span></p>
        <Peek ref="peek" class="peek" />
      </div>
    </section>
  </main>
</template>

<style scoped>
/* Three grounds: acid to open and close with, paper to read on, and ink for what is
   loud. Coral is what just changed, and what to touch. Teal is the shade of both
   greens: the form of a creature, and the values in the code. */
.home { --ground: var(--x-acid); --print: var(--x-ink); --text: var(--x-ink); --skin: var(--x-acid); --deep: #23705c; --thin: #b7d133; --shade: #b1ca35; --quiet: #48592f; --word: var(--x-ink); --value: #0b5f4d; --edge: max(24px, calc((100vw - 1200px) / 2)); color: var(--text); background: var(--ground); font-size: 17px; line-height: 26px; overflow: clip; margin-top: calc(var(--vp-nav-height) * -1); }
.paper { --ground: #f5f8ea; --shade: #dbe2c8; --quiet: #5b6b60; }
.dark .home { --ground: var(--x-ink); --print: var(--x-acid); --text: #eef4e2; --skin: var(--ground); --deep: #8db13a; --thin: #24584b; --shade: #0a1815; --quiet: #93aa9d; --word: var(--x-acid); --value: #7fdcc0; }
.dark .paper { --ground: #183029; --skin: #183029; --shade: #10231f; --quiet: #93aa9d; }
section { color: var(--text); background: var(--ground); }
section { display: grid; grid-template-columns: 520px minmax(0, 1fr); column-gap: 40px; padding: 88px var(--edge); }
h2 { font-size: 32px; line-height: 36px; font-weight: 700; }
p { text-wrap: pretty; }
.words p { margin-top: 16px; max-width: 500px; }
.home :deep(.words code) { font: 600 14px var(--vp-font-family-mono); font-stretch: 80%; }
.home :deep(a:not(.button)) { font-weight: 700; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.home :deep(a:not(.button):hover) { text-decoration-color: var(--x-signal); }
.home :deep(:is(a, button):focus-visible) { outline: 2.5px solid var(--print); outline-offset: 5px; }

/* Below the hero, its two columns go on: what it is and its code on the left, the
   picture and what you can do to it on the right. */
@media (min-width: 1000px) {
  .whole { grid-area: 1 / 2 / 4 / 3; }
  section > :deep(.script) { grid-area: 2 / 1 / 4 / 2; align-self: end; margin-top: 28px; }
  section > :deep(.picture) { grid-area: 1 / 2 / 3 / 3; }
  section > :deep(.controls) { grid-area: 3 / 2; margin-top: 28px; }
  /* A list has the whole width for its row. */
  .row > :deep(.script) { grid-area: 1 / 2; align-self: start; margin-top: 0; }
  .row > :deep(.picture) { grid-area: 2 / 1 / 3 / 3; margin-top: 40px; }
  /* Its small heading is level with the large one beside it. */
  dl.whole { margin-top: -6px; }
}
dd { margin: 0; }
dl { margin: 0; font-weight: 700; }
dl > div { display: grid; gap: 4px 40px; }
dt { grid-column: 1 / -1; font: 800 14px/36px var(--vp-font-family-mono); font-stretch: 80%; }
.uses { grid-template-columns: 1fr 1fr; font-size: 20px; line-height: 30px; }
.logos { grid-template-columns: repeat(4, 1fr); margin-top: 40px; font-size: 15px; line-height: 20px; }
.logos svg { width: 56px; height: 56px; margin: 8px 0 12px; fill: var(--print); }
/* What is loud again: the page, printed the other way around. */
.loud { --ground: var(--x-ink); --print: var(--x-acid); --text: #eef4e2; --quiet: #93aa9d; }
.speed { display: block; padding-block: 64px 56px; }
.loud :deep(h2) { color: var(--print); }
.dark .loud { --ground: var(--x-acid); --print: var(--x-ink); --text: var(--x-ink); --quiet: #48592f; }
.small { margin-top: 20px; }
.small a { white-space: nowrap; }
/* Code with no picture beside it, so it is one itself. */
.types { font-size: 17px; line-height: 30px; }
.end { padding-bottom: 0; border-bottom: 2.5px solid var(--print); }
.end .install { margin-top: 28px; }
.end .words { padding-bottom: 88px; }
.last { display: flex; gap: 24px; line-height: 36px; }
.last button { font: inherit; font-weight: 700; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.peek { height: 317px; }
.end > :last-child { align-self: end; }

/* What it is and how to get it on the left, and the enemy on the right, with the line
   that moves its bar. */
.hero { align-content: center; min-height: min(100vh, 960px); padding-top: calc(var(--vp-nav-height) + 16px); padding-bottom: 40px; }
@media (min-width: 1000px) {
  .hero .words { grid-area: 1 / 1 / 4 / 2; align-self: center; }
  .hero > .picture { grid-area: 1 / 2; height: clamp(300px, 100vh - 300px, 500px); }
  .hero > .script { grid-area: 2 / 2; align-self: start; margin-top: 24px; }
  .hero > .controls { margin-top: 8px; }
}
.hero .install :deep(.links) { display: flex; flex-wrap: wrap; gap: 8px 28px; }
.how .picture { height: 480px; }
/* Its longest line may reach into the gap. */
@media (min-width: 1000px) { .how .script :deep(code) { white-space: pre; } }
/* The game has the colors of the page, so a line shows where it ends. */
.whole > :deep(.demo) { margin-block: 0; outline: 2.5px solid var(--print); }
.whole > :deep(.note) { margin-top: 12px !important; color: var(--quiet); }
h1 { font: 400 66px/0.94 var(--x-font-display); }
.hero .words p { margin-top: 20px; }
.hero .install { margin-top: 28px; }
/* On a low screen, all of it still fits. */
@media (min-width: 1000px) and (max-height: 800px) {
  .hero { padding-top: calc(var(--vp-nav-height) + 4px); padding-bottom: 16px; }
  h1 { font-size: 58px; }
}
/* What a step did, in the code and in the picture alike. Filled: it changed.
   Only a line around it: it was worked out again, and is the same. */
.home :deep(.mark) { display: inline-block; vertical-align: top; padding: 0 5px; margin: 0 -5px; }
.home :deep(.mark.now.changed) { background: var(--x-signal); color: var(--x-ink); }
.home :deep(.mark.now.same) { box-shadow: inset 0 0 0 2.5px var(--x-signal); }
.home :deep(.mark.pointed) { outline: 2.5px solid var(--print); outline-offset: -2.5px; }

.home :deep(.dot) { display: inline-block; width: 16px; height: 16px; vertical-align: -2px; border-radius: 50%; border: 2.5px solid var(--print); background: var(--x-signal); }
.home :deep(.dot.same) { border-color: var(--x-signal); background: var(--ground); }

@media (max-width: 999px) {
  section { grid-template-columns: minmax(0, 1fr); padding-block: 56px; row-gap: 24px; }
  section > :deep(.picture) { order: 1; }
  /* What to press is right below the picture, and the code follows. */
  section > :deep(.controls) { order: 2; }
  section > :deep(.script) { order: 3; }
  /* The enemy comes right after what xeno is, and how to get it follows. */
  .hero { padding-top: calc(var(--vp-nav-height) + 16px); row-gap: 20px; }
  .hero .words { display: contents; }
  .hero .words p { margin-top: 0; }
  .hero > .script { order: 1; }
  .hero > .picture { height: 380px; }
  .hero .install { order: 3; margin-top: 20px; }
  .how .picture { height: 440px; }
  h1 { font-size: min(66px, 11vw); }
}
@media (max-width: 607px) {
  .home { --edge: 20px; }
  h2 { font-size: 28px; line-height: 32px; text-wrap: balance; }
  dl > div { column-gap: 12px; }
  .uses { row-gap: 8px; font-size: 16px; line-height: 22px; }
  .logos { font-size: 13px; }
  .logos svg { width: 44px; height: 44px; }
  /* As large as it gets with the button and the code still in view. */
  .how .picture { height: clamp(240px, 100svh - 396px, 300px); }
  .hero > .picture { height: clamp(220px, 100svh - 560px, 300px); }
  section > :deep(.script) { font-size: 12.5px; line-height: 19px; }
  section > :deep(.script code) { min-height: 19px; tab-size: 24px; }
  section > :deep(.script .dot) { top: 1.5px; }
  /* The margin gives it slack: Safari rounds the tab up, and would put all of it on the next line. */
  section > :deep(.script .mark) { max-width: calc(100% - 19px); margin-right: -12px; padding-left: 21px; text-indent: -16px; }
  .wide { display: none; }
  .end { row-gap: 40px; }
  .end .words { padding-bottom: 0; }
  .peek { height: 172px; }
}
/* A short phone needs the room between the functions. */
@media (max-width: 607px) and (max-height: 700px) { .script :deep(.empty) { display: none; } }
</style>
