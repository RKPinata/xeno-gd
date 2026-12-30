<script setup lang="ts">
// A picture of one or more creatures. It is told how each should look, and moves
// them there. When they have arrived it stops drawing, until something changes.
import { useData } from 'vitepress'
import { computed, inject, onBeforeUnmount, onMounted, ref, watch, type ShallowRef } from 'vue'
import { FALL, FRONT, project, TILT } from './outline'
import type { createPress, Pose } from './print'

/** Where a creature belongs. What is left out stays at rest. */
export interface Figure {
  x: number
  y: number
  size: number
  level?: number
  /** Where its ink was, for as long as the difference should stay marked. */
  was?: number
  turn?: number
  down?: boolean
  shut?: boolean
  gone?: boolean
  /** Counts the times it was hit: it gives way when this goes up. */
  hits?: number
  /** Counts the times it ran: its eyes light up when this goes up. */
  runs?: number
  /** Which way it faces while they are lit, if not the way of `turn`. */
  look?: number
  /** Whether its eyes stay lit, or have a line around them: because they were looked at again, or pointed at. */
  lit?: boolean
  asked?: boolean
  pointed?: boolean
}
const { cast, curious = 0, label } = defineProps<{
  cast: (width: number, height: number) => Figure[]
  /** How far the first creature turns towards the pointer, to say it can be touched. */
  curious?: number
  label: string
}>()

const { isDark } = useData()
const press = inject<ShallowRef<ReturnType<typeof createPress> | undefined>>('press')!
const box = ref<HTMLElement>()
const canvas = ref<HTMLCanvasElement>()
const size = ref<[number, number]>([840, 500])
const printed = ref(false)
const figures = computed(() => cast(...size.value))
const NEWS = 0.9 // seconds that eyes stay lit, and as long as anything on the page stays coral

interface Actor { pose: Pose; speed: { turn: number; fall: number; squash: number; here: number }; awake: number; fresh: number; seen: Figure }
let actors: Actor[] = []
let still = false
let visible = false
let handle = 0
let last = 0
const pointer = { x: 0, y: 0 }

const enter = (figure: Figure): Actor => ({
  pose: { x: figure.x, y: figure.y, size: figure.size, level: figure.level ?? 1, was: figure.was ?? figure.level ?? 1, turn: figure.turn ?? 0, nod: 0, fall: figure.down ? 1 : 0, eyes: figure.shut ? 0 : 1, alert: figure.lit ? 1 : 0, asked: figure.asked ? 1 : 0, pointed: 0, squash: 0, here: figure.gone ? 0 : 1 },
  speed: { turn: 0, fall: 0, squash: 0, here: 0 },
  awake: 0,
  fresh: 0,
  seen: figure,
})

/** Moves one actor on, and says whether it is still on its way. */
const step = (actor: Actor, figure: Figure, delta: number, isFirst: boolean) => {
  const { pose, speed, seen } = actor
  if (figure.runs !== seen.runs) actor.awake = NEWS
  if ((figure.hits ?? 0) > (seen.hits ?? 0) && !still) speed.squash = 7
  if ((figure.level ?? 1) !== (seen.level ?? 1)) actor.fresh = 0.5
  actor.seen = figure
  actor.awake = Math.max(0, actor.awake - delta)
  actor.fresh = Math.max(0, actor.fresh - delta)

  Object.assign(pose, { x: figure.x, y: figure.y, size: figure.size })
  const to = {
    level: figure.level ?? 1,
    turn: ((actor.awake > 0 ? figure.look : undefined) ?? figure.turn ?? 0) + (isFirst ? pointer.x * curious : 0),
    nod: isFirst ? pointer.y * curious * 0.5 : 0,
    fall: figure.down ? 1 : 0,
    eyes: figure.shut ? 0 : 1,
    alert: actor.awake > 0 || figure.lit ? 1 : 0,
    asked: figure.asked ? 1 : 0,
    pointed: figure.pointed ? 1 : 0,
    squash: 0,
    here: figure.gone ? 0 : 1,
  }
  if (still) {
    // Nothing travels: a creature is where it was, and then where it belongs.
    Object.assign(pose, { ...to, was: figure.was ?? (actor.fresh > 0 ? pose.was : to.level) })
    return actor.awake > 0 || actor.fresh > 0
  }
  const drift = (name: 'level' | 'nod' | 'eyes' | 'alert' | 'asked' | 'pointed', rate: number) => { pose[name] += (to[name] - pose[name]) * (1 - Math.exp(-rate * delta)) }
  const spring = (name: keyof Actor['speed'], stiff: number, damp: number) => {
    speed[name] += ((to[name] - pose[name]) * stiff - speed[name] * damp) * delta
    pose[name] += speed[name] * delta
  }
  drift('level', 22)
  drift('nod', 8)
  drift('eyes', 24)
  drift('alert', to.alert ? 40 : 8)
  drift('asked', 24)
  drift('pointed', 40)
  spring('turn', 150, 17)
  spring('fall', 90, 13)
  spring('squash', 320, 15)
  spring('here', 210, 20)
  pose.here = Math.max(0, pose.here)
  pose.squash = Math.max(-0.12, pose.squash)
  // The ink that has just gone, or come, stays marked for a moment.
  if (figure.was !== undefined) pose.was += (figure.was - pose.was) * (1 - Math.exp(-22 * delta))
  else if (actor.fresh < 0.25) pose.was += (pose.level - pose.was) * (1 - Math.exp(-7 * delta))
  const left = Math.max(...(['level', 'turn', 'nod', 'fall', 'eyes', 'alert', 'asked', 'pointed', 'squash', 'here'] as const).map((name) => Math.abs(to[name] - pose[name])), Math.abs((figure.was ?? pose.level) - pose.was), ...Object.values(speed).map((one) => Math.abs(one) / 10))
  if (left > 0.002 || actor.awake > 0) return true
  Object.assign(pose, to, { was: figure.was ?? to.level })
  return false
}

// The flat drawing is the logo, laid into the same view as the solid one.
const matrix = (figure: Figure) => {
  const [turn, lean, unit] = [figure.turn ?? 0, TILT - (figure.down ? FALL : 0), figure.size / 57]
  const [x, y] = project(figure, [0, 0])
  return `matrix(${unit * Math.cos(turn)} ${-unit * Math.sin(turn) * Math.sin(lean)} 0 ${unit * Math.cos(lean)} ${x} ${y}) translate(-32 -32)`
}
/** The eyes are on the front of it, but it has no sides that would keep them inside if they went all the way. */
const forward = ({ turn = 0, down }: Figure) => `translate(${(FRONT * Math.tan(turn)) / 2} ${(FRONT * Math.tan(TILT - (down ? FALL : 0))) / Math.cos(turn) / 3})`
/** How far down the ink goes to, and how far down it went. */
const surface = (level = 1) => (level >= 1 ? 0 : level <= 0 ? 64 : 60.5 - 57 * level)
const LOGO = 'M14 14L50 50M50 14L14 50'

const draw = () => {
  const style = getComputedStyle(box.value!)
  const ink = (name: string) => style.getPropertyValue(name).trim()
  const [width, height] = size.value
  press.value!.print(canvas.value!, width, height, actors.map((actor) => actor.pose), { ink: ink('--print'), ground: ink('--skin'), shade: ink('--shade'), deep: ink('--deep'), thin: ink('--thin'), signal: ink('--x-signal'), night: isDark.value })
  printed.value = true
}
const loop = (time: number) => {
  handle = 0
  if (!press.value) return // the reader is leaving the page
  // Small steps keep the springs stable when frames are slow. The first frame has
  // nothing before it to measure from.
  let delta = last ? Math.max(1 / 240, Math.min(0.1, (time - last) / 1000)) : 1 / 60
  last = time
  let moving = false
  if (actors.length !== figures.value.length) actors = figures.value.map(enter)
  while (delta > 0) {
    moving = actors.map((actor, i) => step(actor, figures.value[i], Math.min(delta, 1 / 90), i === 0)).some(Boolean)
    delta -= 1 / 90
  }
  draw()
  if (moving) wake()
  else last = 0
}
const wake = () => {
  if (handle || !visible || !press.value) return
  handle = requestAnimationFrame(loop)
}

const look = (event: PointerEvent) => {
  if (!curious || still || event.pointerType !== 'mouse') return
  const { left, top, width, height } = box.value!.getBoundingClientRect()
  const [first] = figures.value
  pointer.x = Math.max(-1, Math.min(1, ((event.clientX - left - first.x) / width) * 2))
  pointer.y = Math.max(-1, Math.min(1, ((event.clientY - top - first.y) / height) * 2))
  wake()
}
const lookAway = () => { pointer.x = pointer.y = 0; wake() }

let watchers: { disconnect: () => void }[] = []
onMounted(() => {
  still = matchMedia('(prefers-reduced-motion: reduce)').matches
  const measure = new ResizeObserver(() => { size.value = [box.value!.clientWidth, box.value!.clientHeight] })
  const watcher = new IntersectionObserver((entries) => {
    visible = entries.at(-1)!.isIntersecting
    if (visible) wake()
    else { cancelAnimationFrame(handle); handle = last = 0 }
  }, { rootMargin: '300px' })
  measure.observe(box.value!)
  watcher.observe(box.value!)
  watchers = [measure, watcher]
})
watch([figures, press, isDark], () => wake(), { flush: 'post' })
onBeforeUnmount(() => {
  visible = false
  cancelAnimationFrame(handle)
  for (const watcher of watchers) watcher.disconnect()
})
</script>

<template>
  <div ref="box" class="specimen" role="group" :aria-label="label" @pointermove="look" @pointerleave="lookAway">
    <!-- The same creature without WebGL, and until it is there. -->
    <svg v-if="!printed" aria-hidden="true" :width="size[0]" :height="size[1]">
      <g v-for="(figure, i) in figures" v-show="!figure.gone" :key="i" :transform="matrix(figure)">
        <clipPath :id="`${$.uid}-${i}`"><rect x="0" :y="surface(figure.level)" width="64" height="64" /></clipPath>
        <clipPath :id="`${$.uid}-${i}-was`"><rect x="0" :y="surface(figure.was)" width="64" :height="Math.max(0, surface(figure.level) - surface(figure.was))" /></clipPath>
        <path class="edge" :d="LOGO" />
        <path class="bare" :d="LOGO" />
        <path v-if="figure.was !== undefined" class="fresh" :clip-path="`url(#${$.uid}-${i}-was)`" :d="LOGO" />
        <path class="ink" :clip-path="`url(#${$.uid}-${i})`" :d="LOGO" />
        <g v-if="Math.abs(figure.turn ?? 0) < 1.5" class="eyes" :class="{ drawn: (figure.level ?? 1) < 0.7, lit: figure.lit, asked: figure.asked, pointed: figure.pointed }" :transform="forward(figure)">
          <g v-for="side in [1, -1]" :key="side" :transform="side < 0 ? 'matrix(-1 0 0 1 64 0)' : undefined">
            <path v-for="part in ['around', 'eye']" :key="part" :class="part" :d="figure.shut ? 'M10.5 14Q19 20 26 28Q17 22 10.5 14Z' : 'M10.5 14C18 13.5 25 19 26 28C18 28.5 11 23 10.5 14Z'" />
          </g>
        </g>
      </g>
    </svg>
    <canvas ref="canvas" aria-hidden="true" />
    <slot :width="size[0]" :height="size[1]" />
  </div>
</template>

<style scoped>
.specimen { position: relative; isolation: isolate; }
canvas, svg { position: absolute; inset: 0; width: 100%; height: 100%; pointer-events: none; }
svg { overflow: visible; fill: none; stroke-linecap: round; }
.edge { stroke: var(--print); stroke-width: 21.9; }
.bare { stroke: var(--skin); stroke-width: 21; }
.ink { stroke: var(--print); stroke-width: 21; }
.fresh { stroke: var(--x-signal); stroke-width: 21; }
.around { stroke: none; stroke-width: 1.7; }
.asked .around { stroke: var(--x-signal); }
.pointed .around { stroke: var(--skin); }
.eye { fill: var(--skin); stroke: var(--print); stroke-width: 0.9; }
/* Where there is no ink left to cut them out of, they are drawn with it. */
.drawn .eye { fill: var(--print); }
.lit .eye { fill: var(--x-signal); stroke: var(--x-signal); }
</style>
