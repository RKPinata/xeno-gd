<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, reactive, ref, shallowRef } from 'vue'
import { createGraph, type Step } from './graph'
import { scenarios, type GraphNode } from './scenarios'

const props = defineProps<{ scenario: string }>()
const scenario = scenarios[props.scenario]
if (!scenario) throw new Error(`Unknown scenario "${props.scenario}"`)

const graph = createGraph(scenario)
const values = reactive<Record<string, any>>({ ...graph.values })
const edges = shallowRef(graph.edges())
const state = reactive<Record<string, string>>({})
const runs = reactive<Record<string, number>>({})
const message = ref('')
const code = ref('')
const busy = ref(false)

const frame = ref<HTMLElement>()
const width = ref(640)
let observer: ResizeObserver | undefined
let alive = true
onMounted(() => {
  observer = new ResizeObserver(([entry]) => { width.value = Math.max(280, Math.min(entry.contentRect.width, 720)) })
  observer.observe(frame.value!)
})
onBeforeUnmount(() => { alive = false; observer?.disconnect() })

const byName = new Map(scenario.nodes.map((node) => [node.name, node]))
const x = (node: GraphNode) => {
  // Room for the labels of the outermost nodes.
  const inset = 52
  return inset + node.at[0] * (width.value - 2 * inset) + (node.at[0] - 0.5) * 24
}
const y = (node: GraphNode) => node.at[1] * scenario.height
const line = (from: string, to: string) => {
  const [a, b] = [byName.get(from)!, byName.get(to)!]
  const middle = (x(a) + x(b)) / 2
  return `M${x(a)} ${y(a)}C${middle} ${y(a)} ${middle} ${y(b)} ${x(b)} ${y(b)}`
}
const hexagon = Array.from({ length: 6 }, (_, i) => `${23 * Math.cos((Math.PI / 3) * i)} ${23 * Math.sin((Math.PI / 3) * i)}`).join('L')
const show = (value: any) => (value === undefined ? '' : String(value))
const hot = (from: string, to: string) => ['wrote', 'ran'].includes(state[from]) && ['marked', 'ran'].includes(state[to])

const list = (names: string[]) => names.join(names.length > 2 ? ', ' : ' and ')
const describe = (step: Step) => {
  if (step.type === 'write') return `${step.node} is now ${show(step.value)}.`
  if (step.type === 'mark') return `Marked as possibly stale: ${list(step.nodes)}. Nothing has run yet.`
  if (step.type === 'skip') return `${list(step.nodes)} did not run: nothing ${step.nodes.length > 1 ? 'they read' : 'it reads'} has changed.`
  if (byName.get(step.node)!.kind === 'effect') return `${step.node} ran.`
  return step.changed ? `${step.node} was recomputed: ${show(step.value)}.` : `${step.node} was recomputed and is still ${show(step.value)}.`
}

const wait = (time: number) => new Promise((resolve) => setTimeout(resolve, time))
async function perform(index: number) {
  if (busy.value) return
  busy.value = true
  const action = scenario.actions[index]
  code.value = action.code
  for (const name in runs) delete runs[name]
  const steps = graph.perform(action)
  for (const step of steps) {
    if (step.type === 'write') {
      values[step.node] = step.value
      for (const name in state) delete state[name]
      state[step.node] = 'wrote'
    } else if (step.type === 'mark') {
      for (const name of step.nodes) state[name] = 'marked'
    } else if (step.type === 'skip') {
      for (const name of step.nodes) state[name] = 'skipped'
    } else {
      values[step.node] = step.value
      state[step.node] = step.changed ? 'ran' : 'same'
      runs[step.node] = (runs[step.node] ?? 0) + 1
    }
    message.value = describe(step)
    if (step.type !== 'write' || steps.length > 1) await wait(step.type === 'mark' ? 900 : 700)
    if (!alive) return
  }
  edges.value = graph.edges()
  const effects = steps.filter((step) => step.type === 'run' && byName.get(step.node)!.kind === 'effect').length
  const getters = steps.filter((step) => step.type === 'run').length - effects
  message.value = steps.length <= 1
    ? 'Nothing depends on that value right now, so nothing ran.'
    : `${effects} listener ${effects === 1 ? 'run' : 'runs'}, ${getters} ${getters === 1 ? 'recomputation' : 'recomputations'}.`
  for (const name in state) delete state[name]
  busy.value = false
}
const idle = computed(() => scenario.nodes.map((node) => node.name).join(', '))
</script>

<template>
  <!-- The slot is for GitHub, which shows the text and drops the tag. -->
  <figure class="graph">
    <div ref="frame" class="frame">
      <svg :viewBox="`0 0 ${width} ${scenario.height}`" :width="width" :height="scenario.height" role="img" :aria-label="`Reactive graph of ${idle}`">
        <path v-for="[from, to] in edges" :key="from + to" class="edge" :class="{ hot: hot(from, to) }" :d="line(from, to)" />
        <g v-for="node in scenario.nodes" :key="node.name" class="node" :class="[node.kind, state[node.name]]" :transform="`translate(${x(node)} ${y(node)})`">
          <circle v-if="node.kind === 'ref'" class="shape" r="23" />
          <rect v-else-if="node.kind === 'computed'" class="shape" x="-21" y="-21" width="42" height="42" rx="9" />
          <path v-else class="shape" :d="`M${hexagon}Z`" stroke-linejoin="round" />
          <text class="value" y="5">{{ node.kind === 'effect' ? (runs[node.name] ? `×${runs[node.name]}` : '') : show(values[node.name]) }}</text>
          <text class="name" y="42">{{ node.name }}</text>
        </g>
      </svg>
    </div>
    <div class="controls">
      <button v-for="(action, index) in scenario.actions" :key="action.label" type="button" :disabled="busy" @click="perform(index)">{{ action.label }}</button>
      <code v-if="code">{{ code }}</code>
    </div>
    <p class="message" aria-live="polite">{{ message || 'Circles are state, squares are derived values, hexagons are listeners.' }}</p>
  </figure>
</template>

<style scoped>
.graph { margin: 24px 0; padding: 12px 20px 16px; border-radius: 14px; background: var(--vp-c-bg-soft); }
.frame { width: 100%; overflow: hidden; }
svg { display: block; margin: 0 auto; max-width: 100%; }
.edge { fill: none; stroke: var(--vp-c-text-3); stroke-width: 2; transition: stroke 0.25s; }
.edge.hot { stroke: var(--x-signal); stroke-width: 3.5; }
.shape { fill: var(--vp-c-bg); stroke: var(--vp-c-text-1); stroke-width: 2.5; transition: fill 0.25s, stroke 0.25s; }
text { text-anchor: middle; fill: var(--vp-c-text-1); font: 500 13px var(--vp-font-family-mono); }
.value { font-weight: 700; font-size: 12.5px; }
.marked .shape { stroke: var(--x-signal); stroke-dasharray: 5 4; }
.wrote .shape, .ran .shape { fill: var(--x-signal); stroke: var(--vp-c-text-1); }
.wrote .value, .ran .value { fill: #10231f; }
.same .shape { stroke: var(--x-signal); }
.skipped { opacity: 0.45; }
.controls { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; margin-top: 4px; }
.controls code { font-size: 13px; background: none; padding: 0; color: var(--vp-c-text-2); }
button { min-height: 40px; padding: 0 16px; border-radius: 10px; background: var(--vp-button-brand-bg); color: var(--vp-button-brand-text); font-weight: 600; font-size: 14px; }
button:hover:not(:disabled) { background: var(--vp-button-brand-hover-bg); }
button:disabled { opacity: 0.5; cursor: default; }
button:focus-visible { outline: 3px solid var(--x-signal); outline-offset: 2px; }
.message { margin: 12px 0 0; min-height: 24px; font-size: 14.5px; line-height: 24px; color: var(--vp-c-text-2); }
@media (prefers-reduced-motion: reduce) { .edge, .shape { transition: none; } }
</style>
