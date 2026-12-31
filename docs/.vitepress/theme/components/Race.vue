<script setup lang="ts">
// The changes to a HUD that xeno gets done in one frame, with xeno and with a refresh
// of all labels for each change, side by side. Every change prints one mark, so what got done
// is what you can see of its strip. The first frame is 300 times slower than it is. Then
// xeno is done, and the frames that the other one still needs go by faster, so that it
// does not seem to be stuck. The times are from tools/bench/hud.gd.
import { useData } from 'vitepress'
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import Controls from './Controls.vue'
import { engrave } from './engrave'
import { FRONT, outlineOf, pathOf, project, type Place, type Point } from './outline'

const FRAME = 23500 // changes that fit in 16.7 ms with xeno
const TIMES = 25 // how much longer one takes when it refreshes all 100 labels
const SECONDS = 5 // for the first frame: 300 times as long as it is
const REST = 5 // seconds for all the other frames
const { isDark } = useData()

const lanes = [
  { name: 'xeno', speed: 1, one: '0.7' },
  { name: 'refresh all labels', speed: 1 / TIMES, one: '18' },
]
const box = ref<HTMLElement>()
const strips = ref<HTMLElement[]>([])
const canvases = ref<HTMLCanvasElement[]>([])
const size = ref<[number, number]>([1200, 190])
/** How many frames have passed. Before the first run there is nothing. */
const time = ref(0)
const isRunning = ref(false)
const isDone = computed(() => time.value === TIMES)
/** How much of its work a lane has done. */
const part = (speed: number) => Math.min(1, time.value * speed)
const marks = computed(() => (size.value[0] < 700 ? FRAME / 10 : FRAME)) // a small strip has no room for all of them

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
const outlines = computed(() => [0.3, 5.4].map((wide) => places.value.map((place) => [`${pathOf(outlineOf(place, 1.25).walk(0, 2 * Math.PI))}Z`, ...eyesOf(place, wide)].join('')).join('')))

const holes = computed(() => places.value.flatMap((place) => eyesOf(place, 5.4)).join(''))

let prints: HTMLCanvasElement[] = [] // the strip in ink, and in what is new
let handle = 0
const prepare = () => {
  const style = getComputedStyle(box.value!)
  prints = ['--print', '--x-signal'].map((name) => {
    const print = document.createElement('canvas')
    engrave(print, ...size.value, places.value, holes.value, marks.value, style.getPropertyValue(name).trim(), style.getPropertyValue('--print').trim() === style.getPropertyValue('--x-acid').trim())
    return print
  })
}
const draw = () => {
  if (!prints.length) return
  const [width] = size.value
  canvases.value.forEach((canvas, i) => {
    const [ink, fresh] = prints
    if (canvas.width !== ink.width || canvas.height !== ink.height) Object.assign(canvas, { width: ink.width, height: ink.height })
    const context = canvas.getContext('2d')!
    context.clearRect(0, 0, canvas.width, canvas.height)
    const scale = canvas.width / width
    const front = width * part(lanes[i].speed)
    // The marks of the last quarter of a second are still red.
    const recent = 0.25 * (time.value < 1 ? 1 / SECONDS : (TIMES - 1) / REST)
    const old = isRunning.value && front < width ? Math.max(0, front - Math.max(8, width * recent * lanes[i].speed)) : front
    const copy = (from: HTMLCanvasElement, a: number, b: number) => {
      const [left, wide] = [Math.round(a * scale), Math.round((b - a) * scale)]
      if (wide > 0) context.drawImage(from, left, 0, wide, canvas.height, left, 0, wide, canvas.height)
    }
    copy(ink, 0, old)
    copy(fresh, old, front)
  })
}
// On a small screen the strips and the button only just fit. Both come into view
// before anything runs.
const reveal = () => {
  const boxes = box.value!.querySelectorAll('.lane, .controls')
  const [top, bottom] = [boxes[0].getBoundingClientRect().top, Math.max(...[...boxes].map((one) => one.getBoundingClientRect().bottom))]
  const by = Math.max(0, bottom + 16 - innerHeight) || Math.min(0, top - 16)
  if (by) scrollBy({ top: by, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' })
}
const run = () => {
  nextTick(reveal)
  start()
}
const start = () => {
  cancelAnimationFrame(handle)
  first?.disconnect() // from now on, only the reader runs it
  if (!prints.length) prepare()
  // Without motion there are two pictures: after the first frame, and after the last.
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) { time.value = time.value === 1 ? TIMES : 1; draw(); return }
  isRunning.value = true
  time.value = 0
  let from = 0
  const loop = (now: number) => {
    from ||= now
    const passed = (now - from) / 1000
    time.value = passed < SECONDS ? passed / SECONDS : Math.min(TIMES, 1 + ((passed - SECONDS) / REST) * (TIMES - 1))
    if (isDone.value) isRunning.value = false
    else handle = requestAnimationFrame(loop)
    draw()
  }
  handle = requestAnimationFrame(loop)
}

let watchers: { disconnect: () => void }[] = []
let first: IntersectionObserver | undefined
onMounted(() => {
  const measure = new ResizeObserver(() => { size.value = [strips.value[0].clientWidth, strips.value[0].clientHeight] })
  measure.observe(strips.value[0])
  // The print is made when the reader is nearly here, so that the button answers at once.
  const near = new IntersectionObserver((entries) => {
    if (!entries.at(-1)!.isIntersecting) return
    near.disconnect()
    if (!prints.length) prepare()
  }, { rootMargin: '400px' })
  near.observe(box.value!)
  // The first time, it runs as soon as both strips are in view, and does not scroll.
  first = new IntersectionObserver((entries) => { if (entries.at(-1)!.isIntersecting) start() }, { threshold: 0.9 })
  first.observe(strips.value[1])
  watchers = [measure, near, first]
})
watch([size, isDark], () => { if (prints.length) { prepare(); draw() } }, { flush: 'post' })
onBeforeUnmount(() => {
  cancelAnimationFrame(handle)
  for (const watcher of watchers) watcher.disconnect()
})

const started = computed(() => isRunning.value || time.value > 0)
const done = (speed: number) => (Math.round((FRAME * part(speed)) / 100) * 100).toLocaleString('en-US')
const each = computed(() => (marks.value === FRAME ? 'Each mark is one change.' : 'Each mark is ten changes.'))
const sentence = computed(() => {
  if (isDone.value) return `The same work took xeno 1 frame, and refreshing all labels ${TIMES}.`
  if (time.value < 1) return `One frame at 60 FPS, 300 times slower. ${each.value}`
  return `xeno is done. Refreshing all labels needs ${TIMES - 1} more frames${isRunning.value ? ', now sped up' : ''}.`
})
const label = computed(() => {
  if (isRunning.value) return 'Running'
  if (isDone.value) return 'Run it again'
  return time.value ? 'Run the rest' : 'Run both'
})
const summary = (lane: typeof lanes[number]) => {
  if (isRunning.value || !time.value) return `${lane.name}, before it is done`
  const frames = Math.min(time.value, 1 / lane.speed)
  return `${lane.name}: ${done(lane.speed)} changes in ${frames === 1 ? 'one frame' : `${frames} frames`}`
}
</script>

<template>
  <div ref="box" class="race">
    <h2><b>25×</b> <span>faster than a full HUD refresh</span></h2>
    <div class="side">
      <div class="text"><slot /></div>
      <Controls class="controls" label="Run the same work both ways" :sentence="sentence" :actions="[{ label, run, off: isRunning }]" />
    </div>
    <div v-for="(lane, i) in lanes" :key="lane.name" class="lane">
      <p class="head"><b>{{ lane.name }}</b> <span class="count" :class="{ news: started }">{{ started ? done(lane.speed) : '' }}<span v-if="started" class="more"> changes</span></span> <span class="fact">{{ lane.one }} µs<span class="more"> a change</span></span></p>
      <div ref="strips" class="strip" role="img" :aria-label="summary(lane)">
        <svg aria-hidden="true" :style="{ clipPath: `inset(-2px -2px -2px ${part(lane.speed) * 100}%)` }"><path :d="outlines[0]" /></svg>
        <svg aria-hidden="true" :style="{ clipPath: `inset(-2px ${100 - part(lane.speed) * 100}% -2px -2px)` }"><path :d="outlines[1]" /></svg>
        <canvas ref="canvases" />
        <i v-if="started" class="front" :style="{ left: `${part(lane.speed) * 100}%` }" />
      </div>
    </div>
  </div>
</template>

<style scoped>
.race { display: grid; grid-template-columns: 520px minmax(0, 1fr); column-gap: 40px; align-items: end; }
h2 b { display: block; font: 400 158px/0.8 var(--x-font-display); margin-left: -5px; white-space: nowrap; }
h2 span { display: block; margin-top: 32px; font-size: 32px; line-height: 36px; font-weight: 700; }
.controls { margin-top: 24px; }
.lane { grid-column: 1 / -1; margin-top: 28px; }
.head { display: flex; align-items: baseline; gap: 16px; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; margin-bottom: 8px; white-space: nowrap; }
.head b { font-weight: 800; }
.count { font-weight: 800; padding: 0 5px; }
.count.news { background: var(--x-signal); color: var(--x-ink); }
.fact { margin-left: auto; }
.strip { position: relative; height: clamp(120px, (100vh - 540px) / 2, 210px); }
canvas, svg { position: absolute; inset: 0; width: 100%; height: 100%; }
svg { fill: none; stroke: var(--print); stroke-width: 2.5; }
.front { position: absolute; top: 0; bottom: 0; width: 2.5px; margin-left: -1.25px; background: var(--x-signal); }
@media (max-width: 999px) {
  .race { grid-template-columns: minmax(0, 1fr); }
  h2 b { font-size: min(158px, 25vw); margin-left: -0.03em; }
  /* As everywhere else: the picture first, and then what you can do to it. */
  .side { display: contents; }
  .text { margin-top: 20px; }
  .lane { order: 1; margin-top: 24px; }
  .controls { order: 2; }
  .strip { height: clamp(110px, 18vw, 180px); }
}
@media (max-width: 607px) { h2 span { text-wrap: balance; font-size: 26px; line-height: 30px; margin-top: 20px; } .more { display: none; } .head { gap: 8px; } }
</style>
