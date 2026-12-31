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
// The enemy, its bar, and the code between them: a state, and the line that follows
// it. A hit does all of it at once.
const line = [
  { code: 'var health := X.state(100)' },
  { code: '' },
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
  if (hero.isAtStart) return '`X.effect` keeps the bar up to date. Hit the enemy to see it run.'
  if (hero.values.health <= 0) return 'The enemy is down, and the bar shows 0.'
  return `\`health\` is now ${hero.values.health}, so \`X.effect\` ran again and updated the bar.`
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
  if (!step) return 'Follow one hit, step by step. In a game, all the steps are done before the next line of your code runs.'
  return {
    health: `\`health\` is now ${step.value}. The bar still shows ${step.before}.`,
    $Bar: `The first effect reads \`health\`, so it runs again. The bar now shows ${step.value}.`,
    is_dead: `\`is_dead\` reads \`health\` too, so it is computed again. ${step.changed ? `It is now ${step.value}.` : `It is still ${step.value}, so the second effect does not run.`}`,
    fall: 'The second effect reads `is_dead`, which has changed. So it runs, and calls `fall()`.',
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
        <p>xeno is an addon for Godot&nbsp;4.5+. Say once what a health bar, a label, or a menu shows, and xeno keeps it up to date. It is easier to write than signals, harder to get wrong, and about as&nbsp;fast.</p>
        <Install><a :href="withBase('/guide/introduction.html')">Read the guide</a></Install>
      </div>
      <Stage v-model:pointed="heroPointed" class="picture" :steps="hero" :label="`The enemy, with ${hero.values.health} health, and a health bar that shows ${hero.values.$Bar}`" @hit="hitHero" />
      <Gdscript v-model:pointed="heroPointed" class="script" :lines="line" :marks="hero.marks" />
      <Controls class="controls" label="Hit the enemy" :sentence="heroSentence" :actions="[{ label: hero.isOver ? 'New enemy' : 'Hit the enemy', run: hitHero }]" />
    </section>

    <section class="paper">
      <div class="words">
        <h2>A health bar in 5&nbsp;lines, not&nbsp;14</h2>
        <p>In plain Godot, <code>health</code> and <code>max_health</code> each need a setter that emits a signal, and the bar has to connect to it and do a first update. If you miss a step, the bar shows a wrong number, and Godot reports no error. With xeno, you write only what the bar shows. Reading a value is what connects the bar to&nbsp;it.</p>
      </div>
      <Rewrite class="whole" />
    </section>

    <section ref="howBox" class="paper how">
      <div class="words">
        <h2>xeno makes the connections for&nbsp;you</h2>
        <p><code>X.state</code> holds a value that others can follow. <code>X.effect</code> runs your function right away, and remembers which values it read. When one of them changes, xeno runs the function again. To show the health in a label too, add one more <code>X.effect</code>. The rest stays as it&nbsp;is.</p>
        <p><code>X.derived</code> computes a value from others, such as <code>is_dead</code>. What reads it runs only when the result&nbsp;changes.</p>
        <p><a :href="withBase('/guide/effect.html')">More on effects</a></p>
      </div>
      <Gdscript v-model:pointed="pointed" class="script" :lines="script" :marks="steps.marks" />
      <Stage v-model:pointed="pointed" class="picture" :steps="steps" :label="`The enemy, with ${steps.values.health} health, and a health bar that shows ${steps.values.$Bar}`" @hit="steps.next" />
      <Stepper class="controls" :steps="steps" trigger="Hit it again" again="New enemy" :sentence="sentence" />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Try it on one health bar&nbsp;first</h2>
        <p>xeno is one folder in your project, with no plugin to enable and no autoload. You can use it in a single scene, and leave the rest of your game as it is. It needs Godot&nbsp;4.5 or later, and is free under the MIT&nbsp;license.</p>
        <p><a :href="withBase('/guide/introduction.html#when-to-use-xeno')">When to use xeno, and when not to</a></p>
        <p><a :href="withBase('/guide/getting-started.html#where-it-runs')">All platforms, and web export</a></p>
      </div>
      <dl class="whole">
        <div class="uses"><dt>Good for</dt><dd>Health bars and HUDs</dd><dd>Inventories and shops</dd><dd>Menus and settings</dd><dd>Stats, prices, and totals</dd></div>
        <div class="logos"><dt>Runs on</dt><dd v-for="{ name, only, box, logo } in PLATFORMS" :key="name"><svg :viewBox="box" aria-hidden="true"><path :d="logo" /></svg>{{ name }}<span v-if="only">{{ only }}</span></dd></div>
      </dl>
    </section>

    <section class="paper row">
      <div class="words">
        <h2>Change one row without rebuilding the&nbsp;list</h2>
        <p>The shortest way to show an inventory is a <code>for</code> loop that builds all rows again after every change. With 500 rows, that takes 46&nbsp;ms, almost three frames, and the selected row loses its focus. Changing single rows yourself is fast, but it is more code. <code>X.each</code> is as short as the loop, but it only adds, moves, or frees the rows that changed, in 1 to 2&nbsp;ms.</p>
        <p><a :href="withBase('/guide/lists.html')">More on lists</a></p>
      </div>
      <Team />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Free a node, and its updates stop&nbsp;too</h2>
        <p>An effect belongs to the node whose script creates it, here the bar. When the bar is freed, its effect stops too, so it never writes to a node that is gone. As with a signal connected to a node's method, there is nothing to&nbsp;disconnect.</p>
        <p><a :href="withBase('/guide/lifetime.html')">More on when effects stop</a></p>
      </div>
      <Freed />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Catch mistakes before the game&nbsp;runs</h2>
        <p>A state that starts as a number, text, a vector, or a color keeps that type. Write its class down, such as <code>ReactiveInt</code>, and the editor reports a value of the wrong type, or a <code>.value</code> that you&nbsp;forgot.</p>
        <p><a :href="withBase('/guide/state.html#give-the-value-a-type')">More on types</a></p>
      </div>
      <Gdscript class="whole types" :lines="[
        { code: 'var health: ReactiveInt = X.state(100)' },
        { code: '' },
        { code: 'func _ready():' },
        { code: 'health.value = &quot;full&quot;', inside: true, error: 'Cannot assign a value of type &quot;String&quot; as &quot;int&quot;.' },
        { code: '' },
        { code: 'health -= 10', inside: true, error: 'Invalid operands &quot;ReactiveInt&quot; and &quot;int&quot; for assignment operator.' },
      ]" />
    </section>

    <section class="loud speed">
      <Race>
        <p>A HUD shows 100 values, and one of them changes. You can refresh all 100 labels, or only the one that changed. In plain Godot, you write setters and signals for either. With xeno, you write none, and only the label that reads the value is updated. That is about as fast as doing it by&nbsp;hand.</p>
      </Race>
      <p class="small">These times are for a HUD with 100&nbsp;labels. <a :href="withBase('/guide/performance.html')">How it was measured</a></p>
    </section>

    <section class="paper">
      <div class="words">
        <h2>See it in a whole&nbsp;game</h2>
        <p>In this small shooting gallery, the score, the ammo, and every health bar follow the state of the game. The panel on the right draws that state, and what depends on it. Click an enemy, and the parts that run light&nbsp;up.</p>
        <p><a :href="withBase('/examples.html#how-it-is-built')">How the game is built</a></p>
      </div>
      <div class="whole"><GodotDemo /></div>
    </section>

    <section class="end">
      <div class="words">
        <h2>Add xeno to your game</h2>
        <Install><a :href="withBase('/guide/getting-started.html')">Build your first scene</a></Install>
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
h2 { font-size: 32px; line-height: 36px; font-weight: 700; text-wrap: balance; }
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
.logos svg { width: auto; height: 56px; margin: 8px 0 12px; fill: var(--print); }
.logos span { display: block; font-weight: 500; color: var(--quiet); }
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
  .hero > .picture { grid-area: 1 / 2; height: clamp(300px, 100vh - 336px, 500px); }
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
  h2 { font-size: 28px; line-height: 32px; }
  dl > div { column-gap: 12px; }
  .uses { row-gap: 8px; font-size: 16px; line-height: 22px; }
  .logos { font-size: 13px; }
  .logos svg { height: 44px; }
  /* As large as it gets with the button and the code still in view. */
  .how .picture { height: clamp(240px, 100svh - 396px, 300px); }
  .hero > .picture { height: clamp(188px, 100svh - 592px, 300px); }
  section > :deep(.script) { font-size: 12.5px; line-height: 19px; }
  section > :deep(.script code) { min-height: 19px; tab-size: 24px; }
  section > :deep(.script .dot) { top: 1.5px; }
  /* The margin gives it slack: Safari rounds the tab up, and would put all of it on the next line. */
  section > :deep(.script .mark) { max-width: calc(100% - 19px); margin-right: -12px; padding-left: 21px; text-indent: -16px; }
  .end { row-gap: 40px; }
  .end .words { padding-bottom: 0; }
  .peek { height: 172px; }
}
/* A short phone needs the room between the functions. */
@media (max-width: 607px) and (max-height: 700px) { .script :deep(.empty) { display: none; } }
</style>
