<script setup lang="ts">
import { useRouter, withBase } from 'vitepress'
import { computed, onBeforeUnmount, onMounted, provide, ref, shallowRef, watch } from 'vue'
import type { createPress } from './print'
import Controls from './Controls.vue'
import Frame from './Frame.vue'
import Gdscript from './Gdscript.vue'
import GodotDemo from './GodotDemo.vue'
import Hud from './Hud.vue'
import Install from './Install.vue'
import Peek from './Peek.vue'
import { PLATFORMS } from './platforms'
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
// The enemy, its bar, and the code between them: a state, the effect that reads it,
// and the write. A hit does all of it at once, as it does in a game.
const line = [
  { code: 'var health := X.state(100)' },
  { code: '' },
  { code: 'func _ready():' },
  { code: 'X.effect(', inside: 1 },
  { code: 'func(): $Bar.value = health.value', name: '$Bar', inside: 2 },
  { code: ')', inside: 1 },
  { code: '' },
  { code: 'func take_hit():' },
  { code: 'health.value -= 25', name: 'health', inside: 1 },
]
const hero = useSteps((model) => {
  const health = model.ref('health', 100)
  model.effect('$Bar', () => model.read(health))
  return health
}, (health) => health - 25, (values) => values.health <= 0, true)
const heroPointed = ref<string>()
const hitHero = () => {
  heroPointed.value = undefined
  hero.next()
}
const heroSentence = computed(() => {
  if (hero.isAtStart) return 'The button only changes `health`. The effect updates the bar.'
  if (hero.values.health <= 0) return 'The enemy is down, and the bar shows 0.'
  return `\`health\` is now ${hero.values.health}, so the effect ran again and set the bar.`
})

// --- how it works --------------------------------------------------------------
// The script of the enemy, as it is printed and as the model runs it. Two hits
// are enough: one that stops at `is_dead`, and one that goes all the way.
const HIT = 50
const script = [
  { code: '# enemy.gd' },
  { code: 'var health := X.state(100)' },
  { code: 'var is_dead := X.derived(' },
  { code: 'func(): return health.value <= 0', name: 'is_dead', inside: 1 },
  { code: ')' },
  { code: '' },
  { code: 'func take_hit():' },
  { code: `health.value -= ${HIT}`, name: 'health', inside: 1 },
  { code: '' },
  { code: 'func _ready():' },
  { code: 'X.effect(', inside: 1 },
  { code: 'func(): $Bar.value = health.value', name: '$Bar', inside: 2 },
  { code: ')', inside: 1 },
  { code: 'X.effect(', inside: 1 },
  { code: 'func(): $Sprite.flip_v = is_dead.value', name: '$Sprite', inside: 2 },
  { code: ')', inside: 1 },
]
const steps = useSteps((model) => {
  const health = model.ref('health', 100)
  const isDead = model.computed('is_dead', () => model.read(health) <= 0)
  model.effect('$Bar', () => model.read(health))
  model.effect('$Sprite', () => model.read(isDead))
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
  if (!step) return 'Go through one hit, step by step. In a game, all of it happens before your next line of code runs.'
  return {
    health: `\`health\` is now ${step.value}. The bar still shows ${step.before}.`,
    $Bar: `The first effect reads \`health\`, so it runs again. The bar now shows ${step.value}.`,
    is_dead: `\`is_dead\` reads \`health\` too, so it is worked out again. ${step.changed ? `It is now ${step.value}.` : `It is still ${step.value}, so the second effect doesn't run.`}`,
    $Sprite: '`is_dead` has changed, so the second effect runs and turns the sprite over.',
  }[step.name]!
})

// The first hit is shown by itself, once, as soon as its picture is in view.
const howBox = ref<HTMLElement>()
let shows: IntersectionObserver | undefined
let isShowing = false
onMounted(() => {
  shows = new IntersectionObserver((entries) => {
    if (!entries.at(-1)!.isIntersecting) return
    shows!.disconnect()
    if (!steps.isAtStart) return // the reader was quicker
    isShowing = true
    steps.show()
  }, { threshold: 0.8 })
  shows.observe(howBox.value!.querySelector('.picture')!)
})
onBeforeUnmount(() => shows?.disconnect())
// On a small screen, the reader's first step brings the picture and what to press into
// view, and nothing has to be scrolled after that. What is shown by itself never scrolls.
watch(() => steps.at.step, () => {
  if (isShowing) return
  const boxes = [...howBox.value!.querySelectorAll('.picture, .controls')].map((box) => box.getBoundingClientRect())
  const [top, bottom] = [Math.min(...boxes.map((box) => box.top)), Math.max(...boxes.map((box) => box.bottom))]
  const by = Math.max(0, bottom + 12 - innerHeight) || Math.min(0, top)
  if (by) scrollBy({ top: by, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' })
})
watch(() => [steps.at.step, steps.isPlaying], () => { isShowing &&= steps.isPlaying })

// Two mistakes, and what Godot 4.7.2 says about them.
const mistakes = [
  { code: 'var health := X.state(100)' },
  { code: '' },
  { code: 'func take_hit():' },
  { code: 'health -= 25', inside: 1, error: 'Invalid operands "ReactiveAny" and "int" for assignment operator.' },
  { code: '' },
  { code: '' },
  { code: 'var lives: ReactiveInt = X.state(3)' },
  { code: '' },
  { code: 'func _on_lives_submitted(new_text: String):' },
  { code: 'lives.value = new_text', inside: 1, error: 'Value of type "String" cannot be assigned to a variable of type "int".' },
]

// Some lines of examples/state.gd, as they are there.
const gameState = [
  { code: '# From state.gd' },
  { code: 'extends RefCounted' },
  { code: '' },
  { code: 'const CLIP := 8' },
  { code: '' },
  { code: 'var score := X.state(0)' },
  { code: 'var ammo := X.state(CLIP)' },
  { code: '' },
  { code: 'var wave := X.derived(_get_wave)' },
  { code: '' },
  { code: 'func reload() -> void:' },
  { code: 'ammo.value = CLIP', inside: 1 },
  { code: '' },
  { code: 'func _get_wave() -> int:' },
  { code: 'return score.value / 50 + 1', inside: 1 },
]

// The enemy at the end of the page.
const peek = ref<InstanceType<typeof Peek>>()
const missed = computed(() => { const { misses = 0 } = peek.value ?? {}; return misses === 0 ? '' : misses === 1 ? 'Missed.' : 'Missed again.' })
</script>

<template>
  <main class="home">
    <section class="hero">
      <div class="words">
        <h1>Godot UI that updates&nbsp;itself.</h1>
        <p>xeno is an addon for Godot&nbsp;4.5+. Write what a health bar, a label, or a menu shows, and xeno keeps it up to date. It's easy to write, hard to get wrong, and&nbsp;fast.</p>
        <Install><a :href="withBase('/guide/introduction.html')">Read the guide</a><a :href="withBase('/guide/getting-started.html')">Quick start</a></Install>
      </div>
      <Stage v-model:pointed="heroPointed" class="picture" :steps="hero" :label="`The enemy, with ${hero.values.health} health, and a health bar that shows ${hero.values.$Bar}`" @hit="hitHero" />
      <Gdscript v-model:pointed="heroPointed" class="script" :lines="line" :marks="hero.marks" />
      <Controls class="controls" label="Try the health bar" :sentence="heroSentence" :actions="[{ label: hero.isOver ? 'New enemy' : 'Hit the enemy', run: hitHero }]" />
    </section>

    <section class="paper hud">
      <div class="words">
        <h2>Show a value in as many places as you&nbsp;like</h2>
        <p><code>X.effect</code> creates an effect: a function that runs right away, and again when a value it read changes. Add one for each node that shows the health. You don't have to change the enemy's script. When the HUD is freed, its effects&nbsp;stop.</p>
        <p><a :href="withBase('/guide/effect.html')">More on effects</a></p>
      </div>
      <Hud />
    </section>

    <section ref="howBox" class="paper how">
      <div class="words">
        <h2>Effects only run again when a value they read&nbsp;changes</h2>
        <p><code>X.derived</code> works out a value from other values, and works it out again when one of them changes. If the result is the same, the effects that read it don't&nbsp;run.</p>
        <p><a :href="withBase('/guide/derived.html')">More on derived values</a></p>
      </div>
      <Gdscript v-model:pointed="pointed" class="script" :lines="script" :marks="steps.marks" />
      <Stage v-model:pointed="pointed" class="picture" :steps="steps" :label="`The enemy, with ${steps.values.health} health, and a health bar that shows ${steps.values.$Bar}`" @hit="steps.next" />
      <Stepper class="controls" :steps="steps" trigger="Hit it again" again="New enemy" :sentence="sentence" />
    </section>

    <section class="loud speed">
      <Frame />
    </section>

    <section class="paper row">
      <div class="words">
        <h2>One node for each item in a&nbsp;list</h2>
        <p><code>X.each</code> adds a node when you add an item, and frees it when you remove the item. The other nodes stay, so they keep their focus, their selection, and their running tweens. In a list of 500, one change takes 1 to 2&nbsp;ms.</p>
        <p><a :href="withBase('/guide/lists.html')">More on lists</a></p>
      </div>
      <Team />
    </section>

    <section class="paper">
      <div class="words">
        <h2>Catch mistakes before the game&nbsp;runs</h2>
        <p>If you forget <code>.value</code> in a line like <code>health -= 25</code>, the editor shows an error. Declare the state as a <code>ReactiveInt</code>, and the editor also shows one when you give it a value of the wrong&nbsp;type.</p>
        <p><a :href="withBase('/guide/state.html#give-the-value-a-type')">More on states and types</a></p>
      </div>
      <Gdscript class="whole types" :lines="mistakes" />
    </section>

    <section class="paper row game">
      <div class="words">
        <h2>See it in a whole&nbsp;game</h2>
        <p>This small shooting gallery is made with xeno. Its score and ammo are in <code>state.gd</code>, a script that doesn't use any node, and its HUD reads them from there. <span class="panel">The panel on the right shows the values and effects of the game, and lights up what&nbsp;runs.</span></p>
        <p><a :href="withBase('/examples.html#how-it-is-built')">How the game is built</a></p>
      </div>
      <Gdscript class="script" :lines="gameState" />
      <div class="picture"><GodotDemo /></div>
    </section>

    <section class="end">
      <div class="words">
        <h2>Add xeno to your game</h2>
        <p>xeno is one folder in your project. There is no plugin to turn on and no autoload. You write GDScript, and the core is a compiled GDExtension. Start with a health bar, an inventory, or a settings menu, and leave the rest of your game as it is. It is free, under the MIT&nbsp;license.</p>
        <Install><a :href="withBase('/guide/getting-started.html')">Build your first scene</a><a :href="withBase('/guide/introduction.html#when-to-use-xeno')">When to use xeno, and when not to</a></Install>
      </div>
      <div class="side">
        <dl class="logos"><dt>Runs on</dt><dd v-for="{ name, only, box, logo } in PLATFORMS" :key="name"><svg :viewBox="box" aria-hidden="true"><path :d="logo" /></svg>{{ name }}<span v-if="only">{{ only }}</span></dd></dl>
        <p class="not"><a :href="withBase('/guide/getting-started.html#where-it-runs')">Not on phones or Intel Macs yet</a></p>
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
}
dd { margin: 0; }
dl { margin: 0; font-weight: 700; }
dt { grid-column: 1 / -1; font: 800 14px/36px var(--vp-font-family-mono); font-stretch: 80%; }
.logos { display: grid; grid-template-columns: repeat(4, 1fr); gap: 4px 40px; font-size: 15px; line-height: 20px; }
.logos svg { width: auto; height: 56px; margin: 8px 0 12px; fill: var(--print); }
.logos span { display: block; font-weight: 500; color: var(--quiet); }
/* What is loud again: the page, printed the other way around. */
.loud { --ground: var(--x-ink); --print: var(--x-acid); --text: #eef4e2; --quiet: #93aa9d; }
.speed { display: block; padding-block: 64px 56px; }
.loud :deep(h2) { color: var(--print); }
.dark .loud { --ground: var(--x-acid); --print: var(--x-ink); --text: var(--x-ink); --quiet: #48592f; }
/* Code with no picture beside it, so it is one itself. */
.types { font-size: 17px; line-height: 30px; }
.end { padding-bottom: 0; border-bottom: 2.5px solid var(--print); }
.end .install { margin-top: 28px; }
.end .words { padding-bottom: 88px; }
.last { display: flex; gap: 24px; margin-top: 40px; line-height: 36px; }
.last button { font: inherit; font-weight: 700; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.not { margin-top: 12px; }
.peek { height: 317px; }
.end > :last-child { align-self: end; }

/* What it is and how to get it on the left, and the enemy on the right, with the line
   that moves its bar. */
.hero { align-content: center; min-height: min(100vh, 960px); padding-top: calc(var(--vp-nav-height) + 16px); padding-bottom: 40px; }
@media (min-width: 1000px) {
  .hero .words { grid-area: 1 / 1 / 4 / 2; align-self: center; }
  .hero > .picture { grid-area: 1 / 2; height: clamp(260px, 100vh - 468px, 500px); }
  .hero > .script { grid-area: 2 / 2; align-self: start; margin-top: 24px; }
  .hero > .controls { margin-top: 16px; }
}
/* With room for it, what to press is beside the code, at the line that it runs. */
@media (min-width: 1240px) {
  .hero { grid-template-columns: 520px 352px minmax(0, 1fr); }
  .hero > .picture { grid-area: 1 / 2 / 2 / 4; height: clamp(300px, 100vh - 336px, 500px); }
  .hero > .controls { grid-area: 2 / 3; align-self: end; margin: 0; }
  .hero > .controls :deep(.sentence) { height: 78px; text-wrap: balance; }
}
.install :deep(.links) { display: flex; flex-wrap: wrap; gap: 8px 28px; text-wrap: balance; }
.how .picture { height: 480px; }
/* The game has the colors of the page, so a line shows where it ends. */
.game > .picture > :deep(.demo) { margin: 2.5px; outline: 2.5px solid var(--print); }
.game > .picture > :deep(.note) { margin-top: 12px !important; color: var(--quiet); }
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
  .hero > .picture { height: clamp(240px, 100svh - 490px, 380px); }
  .hero .install { order: 4; margin-top: 20px; }
  .how .picture { height: 440px; }
  h1 { font-size: min(66px, 11vw); }
}
@media (max-width: 607px) {
  .home { --edge: 20px; }
  h2 { font-size: min(28px, 8.2vw); line-height: 32px; }
  .logos { column-gap: 12px; font-size: 13px; }
  /* Only the field of the game, or nothing on it could be made out. */
  .panel { display: none; }
  .game > .picture > :deep(.demo:not(:has(iframe))) { aspect-ratio: 1.138; }
  .game :deep(:is(img, video)) { object-fit: cover; object-position: left; }
  .logos svg { height: 44px; }
  /* As large as it gets with the button and the code still in view. */
  .how .picture { height: clamp(240px, 100svh - 396px, 300px); }
  .hero > .picture { height: clamp(150px, 100svh - 486px, 300px); }
  section > :deep(.script) { --tab: 22px; font-size: 12.5px; line-height: 19px; }
  section > :deep(.script code) { min-height: 19px; }
  section > :deep(.script .dot) { top: 1.5px; }
  .types { font-size: min(14px, 3.9vw); line-height: 24px; }
  .end { row-gap: 40px; }
  .end .words { padding-bottom: 0; }
  .peek { height: 172px; }
}
/* A short phone needs the room between the functions. */
@media (max-width: 607px) and (max-height: 700px) { .script :deep(.empty) { display: none; } }
</style>
