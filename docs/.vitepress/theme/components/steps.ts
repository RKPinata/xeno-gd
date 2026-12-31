// One write, taken apart into the steps it set off.
//
// The model runs the script, and what it reports becomes the steps: nobody writes
// them down by hand. Going back runs the script again from the start, up to there.

import { computed, onBeforeUnmount, reactive, ref } from 'vue'
import { createModel, type Vertex } from './model'

type Model = ReturnType<typeof createModel>
type Values = Record<string, any>
/** Sets up the values and effects of a script, and returns the state to write to. */
export type Script = (model: Model) => Vertex
export interface Step { name: string; before: any; value: any; changed: boolean }
/** What a step did to a line of code and to its part of the picture. */
export interface Mark { changed: boolean; now: boolean }

/** Runs the script and then the writes. Returns what was there before the last one, and what it did. */
function record(script: Script, writes: number, next: (value: any) => any) {
  const values: Values = {}
  let steps: Step[] = []
  const model = createModel((vertex, before) => {
    values[vertex.name] = vertex.value
    steps.push({ name: vertex.name, before, value: vertex.value, changed: vertex.isEffect || !Object.is(before, vertex.value) })
  })
  const state = script(model)
  values[state.name] = state.value
  let start = { ...values }
  steps = []
  for (let i = 0; i < writes; i++) {
    start = { ...values }
    const [before, value] = [state.value, next(state.value)]
    steps = [{ name: state.name, before, value, changed: true }]
    values[state.name] = value
    model.write(state, value)
  }
  return { start, steps }
}

const TRAVEL = 480 // ms that a change is on its way. Stage.vue moves it along in this time.
const PAUSE = 1500 // ms from one step to the next while it plays
const SHOW = 1000 // and while it shows the first write by itself

/** Steps through what each write does. `isOver` says when there is nothing left to write.
 * With `isLive`, there are no steps to take: each write does all of it at once, as it does in a game. */
export function useSteps(script: Script, next: (value: any) => any, isOver: (values: Values) => boolean, isLive = false) {
  const at = reactive({ write: 0, step: 0 })
  // A change that is on its way has not done anything yet.
  const isMoving = ref(false)
  const isPlaying = ref(false)
  let timer: ReturnType<typeof setTimeout> | undefined
  let player: ReturnType<typeof setTimeout> | undefined

  const run = computed(() => record(script, at.write, next))
  const taken = computed(() => run.value.steps.slice(0, at.step))
  const landed = computed(() => (isMoving.value ? taken.value.slice(0, -1) : taken.value))
  const valuesAfter = (steps: Step[]): Values => ({ ...run.value.start, ...Object.fromEntries(steps.map((step) => [step.name, step.value])) })
  const marksOf = (steps: Step[]): Record<string, Mark> => Object.fromEntries(steps.map((step) => [step.name, { changed: step.changed, now: isLive || step === taken.value.at(-1) }]))
  const values = computed(() => valuesAfter(landed.value))
  const isDone = computed(() => at.step === run.value.steps.length)
  const over = computed(() => isDone.value && isOver(valuesAfter(taken.value)))

  const go = (write: number, step: number, moves: boolean) => {
    clearTimeout(timer)
    Object.assign(at, { write, step })
    isMoving.value = moves && !matchMedia('(prefers-reduced-motion: reduce)').matches
    if (isMoving.value) timer = setTimeout(() => { isMoving.value = false }, TRAVEL)
  }
  /** All that a write did, at once. */
  const land = (write: number) => {
    go(write, 1, false)
    at.step = run.value.steps.length
  }
  const forward = () => {
    if (over.value) go(0, 0, false)
    else if (isLive) land(at.write + 1)
    else if (isDone.value) go(at.write + 1, 1, false) // the write itself has nowhere to travel from
    else go(at.write, at.step + 1, true)
  }
  const stop = () => {
    clearTimeout(player)
    isPlaying.value = false
  }
  // From hit to hit, until the enemy is down.
  const play = () => {
    isPlaying.value = true
    forward()
    if (over.value) stop()
    else player = setTimeout(play, PAUSE)
  }
  /** Goes through the first write by itself, and stops at what it did last. */
  const show = () => {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return land(1)
    isPlaying.value = true
    forward()
    if (isDone.value) stop()
    else player = setTimeout(show, SHOW)
  }
  onBeforeUnmount(() => { clearTimeout(timer); stop() })

  return reactive({
    at,
    values,
    /** The steps so far. The last one may still be on its way. */
    taken,
    count: computed(() => run.value.steps.length),
    current: computed(() => taken.value.at(-1)),
    /** What the steps did: to the code at once, and to the picture when they arrive. */
    marks: computed(() => marksOf(taken.value)),
    shown: computed(() => marksOf(landed.value)),
    before: (name: string) => landed.value.find((step) => step.name === name)?.before,
    isMoving,
    isPlaying,
    isDone,
    isOver: over,
    isAtStart: computed(() => at.write === 0),
    next: () => { stop(); forward() },
    play: () => (isPlaying.value ? stop() : play()),
    show,
    back: () => {
      stop()
      if (at.write === 0) return
      if (at.step > 1) return go(at.write, at.step - 1, false)
      go(at.write - 1, 0, false)
      at.step = run.value.steps.length
    },
  })
}
