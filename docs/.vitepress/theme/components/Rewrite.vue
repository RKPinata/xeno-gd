<script setup lang="ts">
// The same enemy and bar by hand and with xeno. The lines that only one of them
// needs come loose, fall, and stay where they land. It happens once without a click,
// so that a reader who only looks sees both.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import Controls from './Controls.vue'
import { heap } from './heap'

interface Line {
  code: string
  /** The same line with xeno, with what is new in brackets. Without it, or `stays`, the line goes. */
  xeno?: string
  stays?: boolean
  /** How far it is indented, by hand and with xeno, and the room above it. */
  level?: [number, number?]
  air?: [number, number]
}
const LINES: Line[] = [
  { code: '# enemy.gd', stays: true },
  { code: 'signal health_changed' },
  { code: 'signal max_health_changed' },
  { code: 'var health := 100:', xeno: 'var health := [X.state(]100[)]', air: [12, 0] },
  { code: 'set(new_health):', level: [1] },
  { code: 'health = new_health', level: [2] },
  { code: 'health_changed.emit()', level: [2] },
  { code: 'var max_health := 100:', xeno: 'var max_health := [X.state(]100[)]' },
  { code: 'set(new_max):', level: [1] },
  { code: 'max_health = new_max', level: [2] },
  { code: 'max_health_changed.emit()', level: [2] },
  { code: '# health_bar.gd', stays: true, air: [24, 24] },
  { code: 'func _ready():', stays: true },
  { code: 'enemy.health_changed.connect(_update)', level: [1] },
  { code: 'enemy.max_health_changed.connect(_update)', level: [1] },
  { code: '_update()', level: [1] },
  { code: 'func _update():', xeno: '[X.effect(func():]', level: [0, 1], air: [12, 0] },
  { code: 'value = 100.0 * enemy.health / enemy.max_health', xeno: 'value = 100.0 * enemy.health[.value] / enemy.max_health[.value)]', level: [1, 2] },
]
const HIGH = 24
const goes = (line: Line) => !line.stays && !line.xeno
const paint = (code: string) => code.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
  .replace(/(#.*)|\b(var|func|signal|set)\b|(\bX\b)|\b\d+(?:\.\d+)?\b/g, (all, comment, keyword, x) => (comment ? `<i>${all}</i>` : keyword ? `<b>${all}</b>` : x ? `<b class="x">${all}</b>` : `<u>${all}</u>`))
  .replaceAll('[', '<mark>').replaceAll(']', '</mark>')

const box = ref<HTMLElement>()
const width = ref(640)
const isNarrow = computed(() => width.value < 500)
/** By hand. Then the lines that go turn red, and fall, while what is left closes up.
    `xeno` is when they lie still. */
const phase = ref<'hand' | 'loose' | 'fallen' | 'xeno'>('hand')
const isThere = computed(() => phase.value === 'fallen' || phase.value === 'xeno')

const layout = computed(() => {
  const [step, letter] = isNarrow.value ? [16, 7.46] : [28, 8.7]
  let [hand, xeno] = [0, 0]
  const lines = LINES.map((line) => {
    hand += line.air?.[0] ?? 0
    if (!goes(line)) xeno += line.air?.[1] ?? 0
    const [before, after = before] = line.level ?? [0]
    const place = { line, x: before * step, y: hand, wide: line.code.length * letter + 10, to: { x: after * step, y: xeno, angle: 0 } }
    hand += HIGH
    if (!goes(line)) xeno += HIGH
    return place
  })
  const height = hand + (isNarrow.value ? HIGH : 0) // where its last line needs two
  // What is lowest falls first. Where there is little room, the widest lie at the bottom.
  const falling = lines.filter(({ line }) => goes(line)).reverse()
  const wide = isNarrow.value ? [...falling].sort((a, b) => b.wide - a.wide) : falling
  heap(wide.map((place) => place.wide), HIGH, width.value).forEach((rest, i) => {
    wide[i].to = { x: rest.x - wide[i].wide / 2 + 5, y: height - rest.y - HIGH / 2, angle: rest.angle }
  })
  return { height, lines: lines.map((place) => ({ ...place, wait: falling.indexOf(place) })) }
})

const READ = 2600 // ms to look at the code by hand before it changes by itself
let timer: ReturnType<typeof setTimeout> | undefined
let watcher: IntersectionObserver | undefined
const swap = () => {
  clearTimeout(timer)
  watcher?.disconnect() // from now on, only the reader switches
  if (phase.value !== 'hand') { phase.value = 'hand'; return }
  const isStill = matchMedia('(prefers-reduced-motion: reduce)').matches
  phase.value = isStill ? 'xeno' : 'loose'
  if (isStill) return
  timer = setTimeout(() => {
    phase.value = 'fallen'
    timer = setTimeout(() => { phase.value = 'xeno' }, 1150)
  }, 900)
}
let measure: ResizeObserver | undefined
onMounted(() => {
  measure = new ResizeObserver(() => { width.value = box.value!.clientWidth })
  measure.observe(box.value!)
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return
  watcher = new IntersectionObserver((entries) => {
    clearTimeout(timer)
    if (entries.at(-1)!.isIntersecting) timer = setTimeout(swap, READ)
  }, { threshold: 0.8 })
  watcher.observe(box.value!)
})
onBeforeUnmount(() => { clearTimeout(timer); watcher?.disconnect(); measure?.disconnect() })

const count = (which: (line: Line) => boolean) => LINES.filter((line) => !line.code.startsWith('#') && which(line)).length
const title = computed(() => (isThere.value ? ['With xeno', count((line) => !goes(line))] : ['In plain Godot', count(() => true)]))
const sentence = computed(() => ({
  hand: 'An enemy and its health bar, connected with signals.',
  loose: 'The red lines only keep the bar in sync. xeno does that for you.',
  fallen: 'The red lines only keep the bar in sync. xeno does that for you.',
  xeno: 'The same bar. It updates when `health` or `max_health` changes.',
}[phase.value]))
</script>

<template>
  <div>
    <p class="title"><b>{{ title[0] }}</b> <span>{{ title[1] }} lines</span></p>
    <div ref="box" class="code" :class="[phase, { narrow: isNarrow }]" :style="{ height: `${layout.height}px` }">
      <p v-for="({ line, x, y, to, wait }, i) in layout.lines" :key="i" class="line" :class="{ goes: goes(line) }" :aria-hidden="goes(line) && isThere"
        :style="{ transform: isThere ? `translate(${to.x}px, ${to.y}px) rotate(${to.angle}rad)` : `translate(${x}px, ${y}px)`, transitionDelay: isThere && wait >= 0 ? `${wait * 35}ms` : undefined, '--in': `${isThere ? to.x : x}px` }">
        <code v-html="paint(isThere && line.xeno ? line.xeno : line.code)" />
      </p>
    </div>
    <Controls class="controls" label="In plain Godot or with xeno" :sentence="sentence" :actions="[{ label: phase === 'hand' ? 'Show it with xeno' : 'Show plain Godot', run: swap }]" />
  </div>
</template>

<style scoped>
.title { display: flex; align-items: baseline; justify-content: space-between; padding-bottom: 8px; margin-bottom: 16px; border-bottom: 2.5px solid var(--print); font-size: 20px; line-height: 28px; }
.title b { font-weight: 700; }
.title span { font-weight: 700; }
.code { position: relative; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; }
.code.narrow { font-size: 12px; }
.line { position: absolute; left: 0; top: 0; transition: transform 0.45s cubic-bezier(0.5, 0, 0.2, 1); }
code { display: block; font: inherit; white-space: pre; }
.narrow .line:last-child { max-width: calc(100% - var(--in)); }
.narrow .line:last-child code { white-space: normal; padding-left: 16px; text-indent: -16px; }
code :deep(b) { font-weight: 800; color: var(--word); }
code :deep(:is(u, .x)) { text-decoration: none; color: var(--value); }
code :deep(i) { font-style: normal; color: var(--quiet); }
code :deep(mark) { background: none; color: inherit; }
.goes code { padding: 0 5px; margin: 0 -5px; transition: background 0.1s; }
.code:not(.hand) .goes code { background: var(--x-signal); color: var(--x-ink); }
.code:not(.hand) .goes code :deep(*) { color: inherit; }
/* They fall, and bounce once. */
.goes { z-index: 1; }
.fallen .goes { transition: transform 0.75s linear(0, 0.04 12%, 0.17 25%, 0.39 38%, 0.69 50%, 1 61%, 0.955 70%, 0.94 77%, 0.96 85%, 1); }
:is(.fallen, .xeno) code :deep(mark) { animation: new 2.6s ease-in; }
@keyframes new { 0%, 90% { background: var(--x-signal); color: var(--x-ink); } }
.controls { margin-top: 28px; }
@media (prefers-reduced-motion: reduce) { .line, .fallen .goes { transition: none; } }
</style>
