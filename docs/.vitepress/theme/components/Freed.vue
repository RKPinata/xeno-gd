<script setup lang="ts">
// A bar that is wired to the enemy's health. Once the bar is freed the wire hangs
// loose, and a hit only changes the enemy.
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Controls from './Controls.vue'
import Gdscript from './Gdscript.vue'
import { outlineOf, pathOf, project, SPAN, type Place, type Point } from './outline'
import { curveOf, useRope } from './rope'
import Specimen, { type Figure } from './Specimen.vue'
import type { Mark } from './steps'

const DAMAGE = 25
const health = ref(100)
const was = ref(100)
const hits = ref(0)
const isFreed = ref(false)
const isDead = computed(() => health.value === 0)
/** What the last thing the reader did has changed. */
const news = ref<string[]>([])
/** The part that is pointed at, here or in the code. */
const pointed = ref<string>()
const marks = computed<Record<string, Mark>>(() => ({
  ...(isFreed.value && { free: { changed: true, now: news.value.includes('free') } }),
  ...(hits.value > 0 && { hit: { changed: true, now: news.value.includes('hit') } }),
  ...(news.value.includes('effect') && { effect: { changed: true, now: true } }),
}))

const hit = () => {
  if (isDead.value) return
  was.value = health.value
  health.value -= DAMAGE
  hits.value++
  news.value = isFreed.value ? ['hit'] : ['hit', 'effect']
}
const free = () => {
  was.value = health.value
  isFreed.value = true
  news.value = ['free']
}
const again = () => {
  health.value = was.value = 100
  hits.value = 0
  isFreed.value = false
  news.value = []
}

const sentence = computed(() => {
  if (!isFreed.value) {
    if (isDead.value) return 'The enemy is down, and the bar shows 0.'
    return news.value.length ? `\`health\` is now ${health.value}, and the bar follows. Now free the bar.` : "The bar follows the enemy's health. Free it, then hit the enemy."
  }
  if (news.value.includes('free')) return 'The bar is gone, and its effect with it. Now hit the enemy.'
  return `\`health\` is now ${health.value}. No effect ran, and there was no error.`
})
const actions = computed(() => {
  if (isDead.value) return [{ label: isFreed.value ? 'Start again' : 'New enemy', run: again }]
  return isFreed.value ? [{ label: 'Hit the enemy', run: hit }, { label: 'Start again', run: again }] : [{ label: 'Free the bar', run: free }]
})

// --- where everything is ----------------------------------------------------------
// The bar has the whole width. Below it is the enemy, with its health on one side
// and the wire on the other.
const TOP = 28 // of the bar, below its name
const picture = ref<InstanceType<typeof Specimen>>()
const size = ref<[number, number]>([640, 400])
const place = (width: number, height: number): Place => {
  const isSmall = width < 500
  const high = Math.min((height - (isSmall ? 86 : 114)) / 0.98, width * 0.5)
  return { x: (isSmall ? 108 : 122) + high * 0.49, y: height - high * 0.51 - 4, size: high, turn: 0.32 }
}
const layout = computed(() => {
  const [width, height] = size.value
  const isSmall = width < 500
  const thick = isSmall ? 30 : 44
  const creature = place(width, height)
  const [top, bottom] = [1, -1].map((end) => project(creature, [(SPAN / 2) * 0.77, (end * SPAN) / 2])[1])
  const y = bottom - (health.value / 100) * (bottom - top)
  const outline = outlineOf({ ...creature, down: isDead.value }, 0)
  // When it is down it has no level: the wire goes to the end of its foot.
  const [left, right] = isDead.value ? [outline.at(4.24), outline.at(2.18)] : [outline.at(outline.level(y, 'Left')), outline.at(outline.level(y, 'Right'))]
  const from: Point = [creature.x + creature.size * 0.49 + (isSmall ? 10 : 22), right[1]]
  const to: Point = [isSmall ? width - 20 : width * 0.86, TOP + thick]
  const floor = height - 14
  return { creature, thick, left, right, from, to, floor, wall: width - 8, long: 1.06 * Math.hypot(to[0] - from[0], floor - to[1]) }
})
const cast = (width: number, height: number): Figure[] => [{ ...place(width, height), level: health.value / 100, was: was.value / 100, hits: hits.value, down: isDead.value, shut: isDead.value }]

const { points, move } = useRope(() => ({ ...layout.value, to: isFreed.value ? undefined : layout.value.to }))
watch([health, isFreed], () => move())
let measure: ResizeObserver | undefined
onMounted(() => {
  measure = new ResizeObserver(([{ contentRect }]) => {
    size.value = [contentRect.width, contentRect.height]
    move(true)
  })
  measure.observe(picture.value!.$el)
})
onBeforeUnmount(() => measure?.disconnect())
</script>

<template>
  <Gdscript v-model:pointed="pointed" class="script" :class="{ stopped: isFreed }" :marks="marks" :lines="[
    { code: '# health_bar.gd' },
    { code: 'func _ready():' },
    { code: 'X.effect(\n\tfunc(): value = enemy.health.value\n)', name: 'effect', inside: true },
    { code: '' },
    { code: '# game.gd' },
    { code: 'func hide_bar():' },
    { code: '$HealthBar.queue_free()', name: 'free', inside: true },
    { code: '' },
    { code: 'func hit_enemy():' },
    { code: '$Enemy.health.value -= 25', name: 'hit', inside: true },
  ]" />
  <Specimen ref="picture" class="picture" :cast="cast" :curious="0.12" :label="`The enemy has ${health} health. ${isFreed ? 'Its bar is gone' : 'Its bar shows the same'}`">
    <svg aria-hidden="true">
      <path :d="pathOf([[size[0] < 500 ? 94 : 102, layout.left[1]], layout.left])" />
      <g :class="{ news: news.includes('effect') }">
        <path :d="pathOf([layout.right, layout.from])" />
        <path :d="curveOf(points)" />
        <circle :cx="points.at(-1)![0]" :cy="points.at(-1)![1]" r="6" />
      </g>
      <rect v-if="isFreed" class="gone" x="1.25" :y="TOP + 1.25" :width="size[0] - 2.5" :height="layout.thick - 2.5" :rx="layout.thick / 2 - 1.25" />
    </svg>
    <Transition name="free"><div v-if="!isFreed" :class="['bar', { pointed: pointed === 'effect' || pointed === 'free' }]" :style="{ top: `${TOP}px`, height: `${layout.thick}px` }" @pointerenter="pointed = 'effect'" @pointerleave="pointed = undefined"><i class="was" :style="{ width: `${was}%` }" /><i class="is" :style="{ width: `${health}%` }" /></div></Transition>
    <p class="name" style="top: -4px"><span class="mark" :class="{ now: news.includes('effect') || news.includes('free'), changed: true, pointed: pointed === 'effect' || pointed === 'free' }">$HealthBar <b>{{ isFreed ? 'freed' : health }}</b></span></p>
    <p class="name" :style="{ top: `${layout.left[1] - 12}px` }"><span class="mark" :class="{ now: news.includes('hit'), changed: true, pointed: pointed === 'hit' }">health <b>{{ health }}</b></span></p>
    <button type="button" class="touch" tabindex="-1" aria-label="Hit the enemy" :style="{ left: `${layout.creature.x - layout.creature.size / 2}px`, width: `${layout.creature.size}px`, top: `${layout.creature.y - layout.creature.size / 2}px` }" @click="hit" @pointerenter="pointed = 'hit'" @pointerleave="pointed = undefined" />
  </Specimen>
  <Controls class="controls" label="Free the bar, then hit the enemy" :sentence="sentence" :actions="actions" />
</template>

<style scoped>
.picture { height: 400px; }
svg { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; fill: none; stroke: var(--print); stroke-width: 2.5; stroke-linejoin: round; pointer-events: none; }
circle { fill: var(--print); }
.news { stroke: var(--x-signal); }
.news circle { fill: var(--x-signal); }
.gone { stroke-dasharray: 2.5 5.5; }
.bar { position: absolute; left: 0; width: 100%; border-radius: 22px; overflow: hidden; }
.bar::after { content: ''; position: absolute; inset: 0; border: 2.5px solid var(--print); border-radius: inherit; }
.bar.pointed { outline: 2.5px solid var(--print); outline-offset: 4px; }
.bar i { position: absolute; inset: 0 auto 0 0; background: var(--print); transition: width 0.12s; }
.bar .was { background: var(--x-signal); }
.free-leave-active { transition: transform 0.35s 0.2s cubic-bezier(0.6, 0, 1, 0.4); }
.free-leave-to { transform: scale(0, 0.3); }
.free-leave-active i.is { background: var(--x-signal); }
.name { position: absolute; left: 0; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; white-space: nowrap; }
.name b { font-weight: 800; }
.touch { position: absolute; bottom: 0; }
/* An effect that has stopped is out of the picture, in the code as well. */
.stopped :deep(.line:nth-child(3) .mark) { color: var(--quiet); outline: 2.5px dotted var(--print); outline-offset: -1.25px; }
@media (prefers-reduced-motion: reduce) { .free-leave-active, .bar i { transition: none; } }
@media (max-width: 607px) { .picture { height: 290px; } }
</style>
