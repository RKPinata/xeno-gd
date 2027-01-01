<script setup lang="ts">
// The enemy as a picture of its script. Each line of code has one part here: its
// ink is `health`, the bar is `$Bar`, its eyes are `is_dead`, and `$Sprite` tips it
// over. A change goes from part to part along a line, in the order it really has.
// A script may have only `health` and `$Bar`. Then the enemy falls when it has none left.
import { computed } from 'vue'
import { FRONT, LINE, outlineOf, pathOf, project, SPAN, taut, type Point } from './outline'
import Specimen, { type Figure } from './Specimen.vue'
import type { useSteps } from './steps'

const { steps, label } = defineProps<{ steps: ReturnType<typeof useSteps>; label: string }>()
/** The part that is pointed at, here or in the code. */
const pointed = defineModel<string>('pointed')
const emit = defineEmits<{ hit: [] }>()

const TURN = -0.32
const GAP = 14 // from the creature to the line around it
const BAR = 26
const NARROW = 560
const CHAR = 8.7 // the width of a letter in the labels
const ASIDE = 20 // from the middle of a dot to the label beside it, as in the code
const BESIDE = 12 // and from the end of a line that has no dot
const PAST = 0.4 // radians past the end of an arm, so that a line leaves it without a corner
const EYE = [13.75, 11, FRONT]

const isNow = (name: string) => steps.shown[name]?.now
const isWhole = computed(() => 'is_dead' in steps.values)
const isDown = computed(() => (isWhole.value ? steps.values.$Sprite : steps.values.health <= 0))
const place = (width: number, height: number) => {
  const isNarrow = width < NARROW
  const beside = BAR + 2 * GAP + LINE + (isNarrow ? 72 : 108)
  const above = isNarrow ? 12 : 0 // for the label of its eyes, which has no room between its arms there
  const size = Math.min((width - beside) / 0.961, (height - above - 2 * GAP - LINE) / 1.023)
  return { x: GAP + LINE / 2 + size * 0.4805, y: (height + above) / 2, size, turn: TURN }
}
/** What a value was before the step that is shown, and then what it is: only the step itself is red. */
const before = (name: string): number => (isNow(name) ? steps.before(name) : steps.values[name])
const cast = (width: number, height: number): Figure[] => [{
  ...place(width, height),
  level: steps.values.health / 100,
  // All of it falls, so all of it is red. In the hero, the red fades by itself.
  was: isWhole.value ? (isNow('$Sprite') ? 1 : before('health') / 100) : undefined,
  hits: steps.at.write,
  down: isDown.value,
  shut: isWhole.value ? steps.values.is_dead : isDown.value,
  lit: isNow('is_dead') && steps.shown.is_dead.changed,
  asked: isNow('is_dead') && !steps.shown.is_dead.changed,
  pointed: pointed.value === 'is_dead',
}]

/** Where everything is, in pixels. */
const layout = (width: number, height: number) => {
  const creature = place(width, height)
  const around = outlineOf(creature, GAP)
  const now = { ...creature, down: isDown.value }
  // As high as the creature is at its side, so that both levels are one line.
  const side = (SPAN / 2) * 0.77
  const [top, bottom] = [project(creature, [side, SPAN / 2])[1], project(creature, [side, -SPAN / 2])[1]]
  const y = bottom - (steps.values.health / 100) * (bottom - top)
  const [upLeft, upRight, downLeft, downRight] = (['topLeft', 'topRight', 'bottomLeft', 'bottomRight'] as const).map(around.tip)
  const right = Math.max(...around.walk(upRight, downRight).map((point) => point[0]))
  // Where the ink meets the line around: beside the arm, and all the way out from there down.
  const isInArms = y < creature.y - creature.size / 4
  const node: Point = [isInArms ? around.at(around.level(y, 'Right'))[0] : right, y]
  const middle = (a: Point, b: Point) => (a[0] + b[0]) / 2
  // The names of the eyes and of the bar are one row. Where the first has no room
  // between the arms, they are above them, and it leaves the line its way down on both sides.
  const isNarrow = width < NARROW
  const row = isNarrow ? around.at(upLeft)[1] : top - 20
  const answer = (`is_dead ${steps.values.is_dead}`.length * CHAR) / 2
  const left = creature.x - (right - creature.x)
  const eyes = isNarrow ? Math.max(around.at(upRight)[0] - ASIDE - answer, left + BESIDE + ASIDE + answer) : middle(around.at(upLeft), around.at(upRight))
  const feet: Point = [middle(around.at(downLeft), around.at(downRight)), around.at(downLeft)[1] + 8]
  // The line goes tight around the creature where it stands, and stays there when
  // it falls: it is where the change went, and there is room inside for both.
  const [toEyes, fromEyes, toFeet]: Point[] = [[eyes + answer + ASIDE, row], [eyes - answer - BESIDE, row], [feet[0] - ('$Sprite'.length / 2) * CHAR - ASIDE, feet[1]]]
  const body = outlineOf(creature, 0)
  // The ink itself, for when it is pointed at. At full health that is all of the creature.
  const inner = outlineOf(creature, -12)
  const ink = steps.values.health >= 100 ? inner.walk(0, 2 * Math.PI) : isInArms ? inner.walk(0, 2 * Math.PI).map(([x, up]): Point => [x, Math.max(up, y + 12)]) : inner.walk(inner.level(y + 12, 'Right'), inner.level(y + 12, 'Left') + 2 * Math.PI)
  return {
    top, bottom, y, right, row, eyes, feet,
    body: `${pathOf(outlineOf(now, 0).walk(0, 2 * Math.PI))}Z`,
    ink: pointed.value === 'health' && steps.values.health > 0 ? `${pathOf(ink)}Z` : '',
    whole: pointed.value === '$Sprite' ? `${pathOf(outlineOf(now, 7).walk(0, 2 * Math.PI))}Z` : '',
    sockets: [-1, 1].map((x) => project(now, [x * EYE[0], EYE[1], FRONT])),
    unit: creature.size / SPAN,
    links: [
      { name: 'health', path: pathOf([[isDown.value ? right : body.at(body.level(Math.min(y, bottom - 8), 'Right'))[0], y], node]) },
      { name: '$Bar', path: pathOf([node, [width - BAR, y]]) },
      ...(isWhole.value ? [{ name: 'is_dead', path: pathOf(taut([node, ...around.walk(around.level(y, 'Right'), upRight - PAST).filter(([x]) => x > toEyes[0]), toEyes])) },
      { name: '$Sprite', path: pathOf(taut([fromEyes, ...around.walk(upLeft + PAST, downLeft - PAST).filter(([x]) => x < fromEyes[0] - 10), toFeet])) }] : []),
    ],
  }
}

/** How a part or its line of code is marked: see `.mark` in Home.vue. */
const look = (name: string) => {
  const mark = steps.shown[name]
  return ['mark', { now: mark?.now, changed: mark?.changed, same: mark && !mark.changed, pointed: pointed.value === name }]
}
const point = (name?: string) => { pointed.value = name }
</script>

<template>
  <Specimen :cast="cast" :curious="0.16" :blinks="!isWhole" :label="label">
    <template #default="{ width, height }">
      <template v-for="at in [layout(width, height)]" :key="0">
        <svg class="under" aria-hidden="true">
          <template v-for="link in at.links" :key="link.name"><path v-if="!steps.shown[link.name]" class="link" :d="link.path" /></template>
        </svg>
        <div class="bar" :class="{ pointed: pointed === '$Bar' }" :style="{ top: `${at.top}px`, height: `${at.bottom - at.top}px` }" @pointerenter="point('$Bar')" @pointerleave="point()">
          <div><i class="was" :class="{ fades: !isWhole }" :style="{ height: `${isWhole ? before('$Bar') : steps.values.$Bar}%` }" /><i class="is" :style="{ height: `${steps.values.$Bar}%` }" /></div>
        </div>
        <svg class="over" aria-hidden="true">
          <template v-for="link in at.links" :key="link.name">
            <path v-if="steps.marks[link.name]" class="gone" :class="{ moving: steps.isMoving && steps.marks[link.name].now }" pathLength="1" :d="link.path" />
          </template>
          <path v-if="at.whole" :d="at.whole" />
          <template v-if="at.ink"><path class="casing" :d="at.ink" /><path class="inside" :d="at.ink" /></template>
          <path class="touch" :d="at.body" @pointerenter="point(isDown ? '$Sprite' : 'health')" @pointerleave="point()" @click="emit('hit')" />
          <circle v-for="([x, y], i) in at.sockets" :key="i" class="touch" :cx="x" :cy="y" :r="at.unit * 8" @pointerenter="point(isWhole ? 'is_dead' : 'health')" @pointerleave="point()" @click="emit('hit')" />
        </svg>
        <template v-for="link in at.links" :key="link.name">
          <i v-if="steps.marks[link.name]" class="dot" :class="{ moving: steps.isMoving && steps.marks[link.name].now, same: steps.shown[link.name]?.changed === false }" :style="{ offsetPath: `path('${link.path}')` }" />
        </template>
        <p class="name health" :class="{ above: steps.values.health < 10, narrow: width < NARROW }" :style="{ left: `${at.right + (width < NARROW ? 9 : 13)}px`, top: `${at.y}px` }" @pointerenter="point('health')" @pointerleave="point()"><span :class="look('health')">health <b>{{ steps.values.health }}</b></span></p>
        <p class="name bar-name" :style="{ top: `${at.row}px` }" @pointerenter="point('$Bar')" @pointerleave="point()"><span :class="look('$Bar')">$Bar <b>{{ steps.values.$Bar }}</b></span></p>
        <p v-if="isWhole" class="name mid" :style="{ left: `${at.eyes}px`, top: `${at.row}px` }" @pointerenter="point('is_dead')" @pointerleave="point()"><span :class="look('is_dead')">is_dead <b>{{ steps.values.is_dead }}</b></span></p>
        <p v-if="isWhole" class="name mid" :style="{ left: `${at.feet[0]}px`, top: `${at.feet[1]}px` }" @pointerenter="point('$Sprite')" @pointerleave="point()"><span :class="look('$Sprite')">$Sprite</span></p>
      </template>
    </template>
  </Specimen>
</template>

<style scoped>
svg { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; fill: none; stroke: var(--print); stroke-width: 2.5; pointer-events: none; }
.link { stroke-dasharray: 2.5 5.5; }
.gone { stroke: var(--x-signal); }
.moving.gone { stroke-dasharray: 1; animation: draw 0.48s cubic-bezier(0.5, 0, 0.3, 1); }
@keyframes draw { from { stroke-dashoffset: 1; } }
.casing { stroke-width: 7.5; }
.inside { stroke: var(--ground); }
.touch { fill: transparent; stroke: none; pointer-events: auto; cursor: pointer; }

.dot.dot { position: absolute; left: 0; top: 0; offset-distance: 100%; offset-rotate: 0deg; }
.moving.dot { animation: travel 0.48s cubic-bezier(0.5, 0, 0.3, 1); }
@keyframes travel { from { offset-distance: 0%; } }

.bar { position: absolute; right: 0; width: 26px; border-radius: 13px; }
.bar div { position: absolute; inset: 0; border-radius: inherit; overflow: hidden; background: var(--ground); }
.bar div::after { content: ''; position: absolute; inset: 0; border: 2.5px solid var(--print); border-radius: inherit; }
.bar.pointed { outline: 2.5px solid var(--print); outline-offset: 4px; }
.bar i { position: absolute; inset: auto 0 0; background: var(--print); transition: height 0.12s; }
.bar .was { background: var(--x-signal); }
.bar .fades { transition: height 0.4s 0.25s cubic-bezier(0.2, 0.7, 0.3, 1); }

.name { position: absolute; background: var(--ground); box-shadow: 5px 0 var(--ground), -5px 0 var(--ground); font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; white-space: nowrap; cursor: default; }
.name b { font-weight: 800; }
.health { margin-top: 15px; }
.health.above { margin-top: 0; transform: translateY(calc(-100% - 15px)); }
.narrow { box-shadow: none; }
.narrow b { display: block; }
.bar-name { right: 0; transform: translateY(-50%); }
.mid { transform: translate(-50%, -50%); }
@media (prefers-reduced-motion: reduce) { .bar i { transition: none; } }
</style>
