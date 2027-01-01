<script setup lang="ts">
// A HUD that shows the enemy's health. The reader adds a warning to it, closes it, and
// opens it again. Each of its parts hangs on a wire of its own from the enemy.
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Controls from './Controls.vue'
import Gdscript, { type Line } from './Gdscript.vue'
import { outlineOf, pathOf, project, SPAN, type Place, type Point } from './outline'
import { curveOf, useRope } from './rope'
import Specimen, { type Figure } from './Specimen.vue'

const DAMAGE = 25
const LOW = 25
const ALL = ['$Bar', '$Number', '$Warning'] as const
const health = ref(100)
const hits = ref(0)
const isOpen = ref(true)
const hasWarning = ref(false)
const isDead = computed(() => health.value === 0)
const isLow = computed(() => health.value <= LOW)
const parts = computed(() => (hasWarning.value ? ALL : ALL.slice(0, 2)))

// --- what the reader can do -------------------------------------------------------
/** What has just changed or run: `health`, the line that writes it, and the effects. */
const news = ref<string[]>([])
const sentence = ref('The bar and the number both show `health`.')
const pointed = ref<string>()
const say = (text: string, ...what: string[]) => {
  sentence.value = text
  news.value = what
  pointed.value = undefined // or its line would hide what is red
}
const ran = computed(() => (isOpen.value ? parts.value : []))
const whatRan = computed(() => (!isOpen.value ? 'No effect ran' : hasWarning.value ? 'All three effects ran' : 'Both effects ran'))

const hit = () => {
  health.value -= DAMAGE
  hits.value++
  say(`\`health\` is now ${health.value}. ${whatRan.value}${isOpen.value ? '' : ', because the HUD is freed'}.`, 'health', 'hit', ...ran.value)
}
const heal = () => {
  health.value = 100
  say(`\`health\` is 100 again. ${whatRan.value}.`, 'health', ...ran.value)
}
const add = () => {
  hasWarning.value = true
  say(isLow.value ? 'The new effect ran right away, so the warning is already there.' : `The new effect ran right away. The warning shows at ${LOW} or less.`, '$Warning')
}
const close = () => {
  isOpen.value = false
  say(`The HUD is freed, and its effects have stopped. Now ${isDead.value ? 'heal' : 'hit'} the enemy.`)
}
const open = () => {
  isOpen.value = true
  say(`The new HUD shows ${health.value} from the start.`, ...ran.value)
}
const actions = computed(() => [
  isDead.value ? { label: 'Heal the enemy', run: heal } : { label: 'Hit the enemy', run: hit },
  !hasWarning.value ? { label: 'Add a warning', run: add } : isOpen.value ? { label: 'Close the HUD', run: close } : { label: 'Open the HUD', run: open },
])

const marks = computed(() => Object.fromEntries(news.value.map((name) => [name, { changed: true, now: true }])))
const effect = (name: string, code: string, later = false) =>
  [{ code: 'X.effect(', inside: 1 }, { code: `func(): ${code}`, name, inside: 2 }, { code: ')', inside: 1 }].map((line) => ({ ...line, later, stopped: !isOpen.value }))
const script = computed<Line[]>(() => [
  { code: '# enemy.gd' },
  { code: 'class_name Enemy' },
  { code: '' },
  { code: 'var health := X.state(100)' },
  { code: '' },
  { code: 'func take_hit():' },
  { code: `health.value -= ${DAMAGE}`, name: 'hit', inside: 1 },
  { code: '' },
  { code: '# hud.gd' },
  { code: '@export var enemy: Enemy' },
  { code: '' },
  { code: 'func _ready():' },
  ...effect('$Bar', '$Bar.value = enemy.health.value'),
  ...effect('$Number', '$Number.text = str(enemy.health.value)'),
  ...effect('$Warning', `$Warning.visible = enemy.health.value <= ${LOW}`, !hasWarning.value),
])

// --- where everything is ------------------------------------------------------------
interface Box { x: number; y: number; wide: number; high: number }
const NARROW = 500
const FLAT = 420
const NAME = 30 // from the top of a name to what it names
const size = ref<[number, number]>([640, 470])
/** Too narrow for the name of `health` beside the creature. */
const isNarrow = computed(() => size.value[0] < NARROW)
/** Too low for large parts, as on a phone. Beside the code, it can be narrow and high. */
const isSmall = computed(() => size.value[1] < FLAT)
const place = (width: number, height: number): Place => {
  const high = Math.min((height - (isSmall.value ? 92 : 112)) / 0.98, width * 0.47)
  return { x: (isNarrow.value ? 0 : 92) + high * 0.49 + 4, y: height - high * 0.51 - 4, size: high, turn: 0.32 }
}
const layout = computed(() => {
  const [width, height] = size.value
  const small = isSmall.value
  const creature = place(width, height)
  const outline = outlineOf({ ...creature, down: isDead.value }, 0)
  // As high as the ink is at its side. Down, it has none, and these are its sides.
  const [top, bottom] = [1, -1].map((end) => project(creature, [(SPAN / 2) * 0.77, (end * SPAN) / 2])[1])
  const y = bottom - (health.value / 100) * (bottom - top)
  const [left, right] = isDead.value ? [4.24, 2.18].map(outline.at) : (['Left', 'Right'] as const).map((side) => outline.at(outline.level(y, side)))
  const from: Point = [creature.x + creature.size * 0.49 + (isNarrow.value ? 8 : 20), right[1]]

  const column = width - (small ? 98 : isNarrow.value ? 126 : 150)
  const bar: Box = { x: 0, y: NAME, wide: width, high: small ? 30 : 40 }
  const number: Box = { x: column, y: bar.y + bar.high + (small ? 34 : 52), wide: width - column, high: small ? 40 : isNarrow.value ? 52 : 64 }
  const warning: Box = { x: column, y: number.y + number.high + (small ? 36 : 56), wide: width - column, high: small ? 34 : 44 }
  const plugs: Point[] = [[(from[0] + column) / 2, bar.y + bar.high], [column - 14, number.y + number.high / 2], [column, warning.y + warning.high / 2]]
  return { from, left, body: `${pathOf(outline.walk(0, 2 * Math.PI))}Z`, stub: pathOf([right, from]), boxes: [bar, number, warning], plugs, floor: height - 14, wall: width - 8 }
})
const cast = (width: number, height: number): Figure[] => [{ ...place(width, height), level: health.value / 100, hits: hits.value, down: isDead.value, shut: isDead.value }]

const ropes = ALL.map((_, i) => useRope(() => {
  const { from, plugs, floor, wall } = layout.value
  const to = plugs[i]
  const drop = floor - from[1]
  // Close to the floor, it hangs less, or it would lie there in a fold.
  const slack = (isSmall.value || isNarrow.value ? 8 + i * 10 : 26 + i * 34) * Math.min(1, drop / 120)
  const tied = 1.12 * Math.hypot(to[0] - from[0], to[1] - from[1]) + slack
  // Let go, it always reaches the floor, and a part of it lies there.
  return { from, floor, wall: wall - i * 22, ...(isOpen.value ? { to, long: tied } : { long: Math.max(tied, drop + 60 + 24 * i) }) }
}))
watch([health, isOpen, hasWarning], () => ropes.forEach((rope) => rope.move()))

// They are hung up when they are nearly in view, and again when the room for them changes.
const picture = ref<InstanceType<typeof Specimen>>()
let isNear = false
let watchers: { disconnect: () => void }[] = []
onMounted(() => {
  const hang = () => { if (isNear) ropes.forEach((rope) => rope.hang()) }
  const measure = new ResizeObserver(([{ contentRect }]) => {
    size.value = [contentRect.width, contentRect.height]
    hang()
  })
  const near = new IntersectionObserver((entries) => {
    if (!entries.at(-1)!.isIntersecting) return
    near.disconnect()
    isNear = true
    hang()
  }, { rootMargin: '400px' })
  watchers = [measure, near]
  for (const watcher of [measure, near]) watcher.observe(picture.value!.$el)
})
onBeforeUnmount(() => watchers.forEach((watcher) => watcher.disconnect()))

const isNews = (...names: readonly string[]) => names.some((name) => news.value.includes(name))
const boxOf = (i: number) => {
  const { x, y, wide, high } = layout.value.boxes[i]
  return { left: `${x}px`, top: `${y}px`, width: `${wide}px`, '--high': `${high}px` }
}
/** Pointing at a part points at its line of code. */
const points = (name: string) => ({ pointerenter: () => { pointed.value = name }, pointerleave: () => { pointed.value = undefined } })
</script>

<template>
  <Gdscript v-model:pointed="pointed" class="script" :lines="script" :marks="marks" />
  <Specimen ref="picture" class="picture" :cast="cast" :curious="0.12" :label="`The enemy has ${health} health. ${isOpen ? 'The HUD shows the same.' : 'The HUD is closed.'}`">
    <svg aria-hidden="true">
      <path class="touch" :d="layout.body" v-on="points('hit')" @click="actions[0].run()" />
      <g :class="{ news: isNews(...parts) }">
        <path :d="layout.stub" />
        <circle :cx="layout.from[0]" :cy="layout.from[1]" r="5.5" />
      </g>
      <template v-for="(part, i) in parts" :key="part">
        <g v-for="wire in [ropes[i].points.value]" :key="0" :class="{ news: isNews(part) }">
          <path :d="curveOf(wire)" />
          <circle :cx="wire.at(-1)![0]" :cy="wire.at(-1)![1]" r="5.5" />
        </g>
        <!-- Where it was, or where the warning will be. -->
        <template v-for="{ x, y, wide, high } in [layout.boxes[i]]" :key="1">
          <rect v-if="!isOpen || (part === '$Warning' && !isLow)" class="gone" :x="x + 1.25" :y="y + 1.25" :width="wide - 2.5" :height="high - 2.5" :rx="Math.min(22, high / 2)" />
        </template>
      </template>
    </svg>
    <template v-if="isOpen">
      <div class="bar" :class="{ pointed: pointed === '$Bar' }" :style="boxOf(0)" v-on="points('$Bar')"><i class="was" :style="{ width: `${health}%` }" /><i :style="{ width: `${health}%` }" /></div>
      <p class="number" :class="{ news: isNews('$Number') }" :style="boxOf(1)" v-on="points('$Number')">{{ health }}</p>
      <p v-if="hasWarning && isLow" class="warning" :class="{ news: isNews('$Warning'), small: isSmall }" :style="boxOf(2)" v-on="points('$Warning')">Low health</p>
    </template>
    <p v-for="(part, i) in parts" :key="part" class="name" :style="{ left: `${layout.boxes[i].x}px`, top: `${layout.boxes[i].y - NAME}px` }">
      <span class="mark" :class="{ now: isNews(part), changed: true, pointed: pointed === part }" v-on="points(part)">{{ part }}<b v-if="!isOpen && !isSmall"> freed</b></span>
    </p>
    <p v-if="!isNarrow" class="name" :style="{ left: 0, top: `${layout.left[1] - 12}px` }">
      <span class="mark" :class="{ now: isNews('health'), changed: true, pointed: pointed === 'hit' }" v-on="points('hit')">health <b>{{ health }}</b></span>
    </p>
  </Specimen>
  <Controls class="controls" label="Change the enemy and its HUD" :sentence="sentence" :actions="actions" />
</template>

<style scoped>
.picture { min-height: 470px; }
svg { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; fill: none; stroke: var(--print); stroke-width: 2.5; stroke-linejoin: round; pointer-events: none; }
circle { fill: var(--print); }
.gone { stroke-dasharray: 2.5 5.5; }
.touch { fill: transparent; stroke: none; pointer-events: auto; cursor: pointer; }
g.news { stroke: var(--x-signal); }
.news circle { fill: var(--x-signal); }

.bar, .number, .warning { position: absolute; height: var(--high); line-height: var(--high); border-radius: 22px; cursor: default; }
.bar { overflow: hidden; }
.bar.pointed { outline: 2.5px solid var(--print); outline-offset: 4px; }
.bar::after { content: ''; position: absolute; inset: 0; border: 2.5px solid var(--print); border-radius: inherit; }
.bar i { position: absolute; inset: 0 auto 0 0; background: var(--print); transition: width 0.12s; }
.bar .was { background: var(--x-signal); transition: width 0.4s 0.25s cubic-bezier(0.2, 0.7, 0.3, 1); }
.number { font-family: var(--x-font-display); font-size: calc(var(--high) * 1.12); white-space: nowrap; }
.number.news { color: var(--x-signal); -webkit-text-stroke: 2.5px var(--print); paint-order: stroke; }
.warning { background: var(--print); color: var(--ground); font-weight: 700; text-align: center; font-size: 16px; }
.warning.small { font-size: 14px; }
.warning.news { background: var(--x-signal); color: var(--x-ink); }
.name { position: absolute; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; white-space: nowrap; cursor: default; }
.name b { font-weight: 800; }
@media (prefers-reduced-motion: reduce) { .bar i { transition: none; } }
/* The code is last here, so nothing is in the way of a line that comes in. */
@media (max-width: 999px) { .script :deep(.later) { display: none; } }
@media (max-width: 607px) {
  .picture { min-height: 300px; }
  .controls :deep(.buttons) { flex-wrap: wrap; row-gap: 12px; }
}
@media (max-width: 359px) { .controls :deep(.sentence) { min-height: 78px; } }
</style>
