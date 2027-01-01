<script setup lang="ts">
// One frame, to scale. What xeno runs in it prints its marks, so what is still empty is
// left for the game. The time is from tools/bench/bench.gd, where the effects do almost
// nothing. It says nothing about labels: Godot takes far longer to lay out a new text.
import { useData, withBase } from 'vitepress'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Controls from './Controls.vue'
import { engrave } from './engrave'
import { FRONT, outlineOf, pathOf, project, type Place, type Point } from './outline'

const FRAME = 83500 // effects that fit in one frame, at 20 µs for a write that 100 of them read
const LENGTH = 16.7 // ms, at 60 FPS
const SOME = 100
const MORE = 1000
const SECONDS = 5 // to fill the frame, which is 300 times slower
const { isDark } = useData()
const box = ref<HTMLElement>()
const strip = ref<HTMLElement>()
const canvas = ref<HTMLCanvasElement>()
const size = ref<[number, number]>([1200, 240])
/** How many effects have run, and how many of them before the last button. */
const spent = ref(0)
const old = ref(0)
const isFilling = ref(false)
const isFull = computed(() => spent.value >= FRAME)
const share = computed(() => spent.value / FRAME)
/** How many effects each mark stands for. Any fewer, and the marks would be too fine to see. */
const each = computed(() => (size.value[0] < 700 ? 40 : 4))

// They turn from one to the next, like the pictures of a film.
const places = computed<Place[]>(() => {
  const [width, height] = size.value
  const high = height * 0.86
  const count = Math.max(2, Math.round(width / (high * 1.24)))
  return Array.from({ length: count }, (_, i) => ({ x: (width / count) * (i + 0.46), y: height * 0.51, size: high, turn: 0.75 - (1.5 * i) / (count - 1) }))
})
// Its eyes are two curves each, from the corner at its temple to the one at its nose.
// They are shut until its marks are there.
const eyesOf = (place: Place, wide: number) => [-1, 1].map((side) => {
  const curve = (bend: number): Point[] => Array.from({ length: 17 }, (_, i) => {
    const along = i / 16
    const out = bend * 4 * along * (1 - along)
    return project(place, [side * (21.5 - 15.5 * along + 0.67 * out), 18 - 14 * along - 0.742 * out, FRONT])
  })
  return `${pathOf([...curve(wide), ...curve(-wide).reverse()])}Z`
})
const [SHUT, OPEN] = [0.3, 5.4]
const outlines = computed(() => [SHUT, OPEN].map((wide) => places.value.map((place) => [`${pathOf(outlineOf(place, 1.25).walk(0, 2 * Math.PI))}Z`, ...eyesOf(place, wide)].join('')).join('')))
const holes = computed(() => places.value.flatMap((place) => eyesOf(place, OPEN)).join(''))

let prints: HTMLCanvasElement[] = [] // the whole strip, in ink and in coral
let handle = 0
let goal = 0 // how many there will be when what is on its way has arrived
const prepare = () => {
  const style = getComputedStyle(box.value!)
  const color = (name: string) => style.getPropertyValue(name).trim()
  const isNight = color('--print') === color('--x-acid')
  prints = ['--print', '--x-signal'].map((name) => {
    const print = document.createElement('canvas')
    engrave(print, ...size.value, places.value, holes.value, FRAME / each.value, color(name), isNight)
    return print
  })
}
/** Shows as much of the prints as has run. */
const draw = () => {
  if (!prints.length || !canvas.value) return
  const { width, height } = prints[0]
  const to = canvas.value
  if (to.width !== width || to.height !== height) Object.assign(to, { width, height })
  const context = to.getContext('2d')!
  context.clearRect(0, 0, width, height)
  const [before, now] = [old.value, spent.value].map((count) => Math.round((count / FRAME) * width))
  for (const [print, from, end] of [[prints[0], 0, before], [prints[1], before, now]] as const) {
    if (end > from) context.drawImage(print, from, 0, end - from, height, from, 0, end - from, height)
  }
}
/** Runs effects up to a number of them. All of them stay coral, or only the last few of them on the way: `tail`. */
const go = (to: number, seconds: number, tail?: number) => {
  first?.disconnect()
  cancelAnimationFrame(handle)
  if (!prints.length) prepare()
  const [start, began] = [spent.value, performance.now()]
  const isStill = matchMedia('(prefers-reduced-motion: reduce)').matches
  old.value = start
  goal = to
  const loop = (now: number) => {
    const t = isStill ? 1 : Math.min(1, (now - began) / seconds / 1000)
    spent.value = Math.round(start + (to - start) * t)
    if (tail) old.value = t === 1 ? to : Math.max(start, spent.value - tail)
    draw()
    if (t < 1) handle = requestAnimationFrame(loop)
    else isFilling.value = false
  }
  handle = requestAnimationFrame(loop)
}
const run = (count: number) => go(Math.min(FRAME, goal + count), 0.25)
const fill = () => { isFilling.value = true; go(FRAME, SECONDS * (1 - share.value), FRAME * 0.05) }
const again = () => { spent.value = goal = 0; run(SOME) }

let watchers: { disconnect: () => void }[] = []
let first: IntersectionObserver | undefined // it runs the first ones by itself, unless the reader was quicker
onMounted(() => {
  const measure = new ResizeObserver(() => { size.value = [strip.value!.clientWidth, strip.value!.clientHeight] })
  measure.observe(strip.value!)
  const near = new IntersectionObserver((entries) => {
    if (!entries.at(-1)!.isIntersecting) return
    near.disconnect()
    if (!prints.length) prepare()
  }, { rootMargin: '400px' })
  near.observe(box.value!)
  first = new IntersectionObserver((entries) => { if (entries.at(-1)!.isIntersecting) run(SOME) }, { threshold: 0.9 })
  first.observe(strip.value!)
  watchers = [measure, near, first]
})
watch([size, isDark], () => { if (prints.length) { prepare(); draw() } }, { flush: 'post' })
onBeforeUnmount(() => {
  cancelAnimationFrame(handle)
  for (const watcher of watchers) watcher.disconnect()
})
const count = computed(() => (Math.round(spent.value / SOME) * SOME).toLocaleString('en-US'))
const time = computed(() => `${(share.value * LENGTH).toFixed(share.value * LENGTH < 1 ? 2 : 1)} ms`)
const percent = computed(() => `${share.value < 0.1 ? (share.value * 100).toFixed(1) : Math.round(share.value * 100)}%`)
const sentence = computed(() => (isFull.value ? `The frame is full, with ${count.value} effects.`
  : `${isFilling.value ? 'One frame, 300 times slower.' : 'This is one frame at 60 FPS.'} Each mark is ${each.value} effects.`))
const actions = computed(() => (isFull.value ? [{ label: 'Start again', run: again }] : [
  { label: 'Fill the frame', run: fill, off: isFilling.value },
  { label: `Run ${MORE.toLocaleString('en-US')} more`, run: () => run(MORE), off: isFilling.value },
]))
</script>

<template>
  <div ref="box" class="frame">
    <h2><b>0.1%</b> <span>of a frame to run 100&nbsp;effects</span></h2>
    <div class="side">
      <p class="text">A write takes 0.25&nbsp;µs when one effect reads the value, and 20&nbsp;µs when 100 effects do. Between writes, effects take no&nbsp;time.</p>
      <Controls class="controls" label="Run effects in one frame" :sentence="sentence" :actions="actions" />
    </div>
    <div class="lane">
      <p class="head"><span class="count">{{ count }} effects</span> <b>{{ time }}</b> <span class="fact">{{ percent }}<span class="more"> of {{ LENGTH }} ms</span></span></p>
      <div ref="strip" class="strip" role="img" :aria-label="`One frame, in which ${count} effects have run. That is ${percent} of it.`">
        <!-- Their eyes open as it passes. -->
        <svg aria-hidden="true" :style="{ clipPath: `inset(-2px -2px -2px ${share * 100}%)` }"><path :d="outlines[0]" /></svg>
        <svg aria-hidden="true" :style="{ clipPath: `inset(-2px ${100 - share * 100}% -2px -2px)` }"><path :d="outlines[1]" /></svg>
        <canvas ref="canvas" />
        <i class="front" :style="{ left: `${share * 100}%` }" />
      </div>
    </div>
    <p class="small">This is the time that xeno takes. What your effects do, such as setting a text, comes on top. <a :href="withBase('/guide/performance.html')">How it was measured</a></p>
  </div>
</template>

<style scoped>
.frame { display: grid; grid-template-columns: 520px minmax(0, 1fr); column-gap: 40px; align-items: end; }
h2 b { display: block; font: 400 158px/0.8 var(--x-font-display); margin-left: -5px; white-space: nowrap; }
h2 span { display: block; margin-top: 32px; font-size: 32px; line-height: 36px; font-weight: 700; }
.controls { margin-top: 24px; }
.lane { grid-column: 1 / -1; margin-top: 36px; }
.head { display: flex; align-items: baseline; gap: 16px; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; margin-bottom: 8px; white-space: nowrap; font-variant-numeric: tabular-nums; }
.head b, .count { font-weight: 800; }
.count { padding: 0 5px; background: var(--x-signal); color: var(--x-ink); }
.fact { margin-left: auto; }
.strip { position: relative; height: clamp(170px, 100vh - 560px, 300px); border: 2.5px solid var(--print); }
canvas, svg { position: absolute; inset: 0; width: 100%; height: 100%; }
svg { fill: none; stroke: var(--print); stroke-width: 2.5; }
.front { position: absolute; top: 0; bottom: 0; width: 2.5px; margin-left: -1.25px; background: var(--x-signal); }
.small { grid-column: 1 / -1; margin-top: 20px; }
@media (max-width: 999px) {
  .frame { grid-template-columns: minmax(0, 1fr); }
  h2 b { font-size: min(158px, 25vw); margin-left: -0.03em; }
  .side { display: contents; }
  .text { margin-top: 20px; }
  .lane { order: 1; margin-top: 24px; }
  .controls { order: 2; }
  .small { order: 3; }
  .strip { height: clamp(140px, 22vw, 200px); }
}
@media (max-width: 607px) { h2 span { text-wrap: balance; font-size: 26px; line-height: 30px; margin-top: 20px; } .head { gap: 8px; } }
@media (max-width: 389px) { .more { display: none; } }
</style>
