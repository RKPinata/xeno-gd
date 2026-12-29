// Runs a scenario on the model and records what happened, in order.

import { createModel, type Vertex } from './model'
import type { Scenario } from './scenarios'

export type Step =
  | { type: 'write'; node: string; value: any }
  | { type: 'mark'; nodes: string[] }
  | { type: 'run'; node: string; value: any; changed: boolean }
  | { type: 'skip'; nodes: string[] }

export function createGraph(scenario: Scenario) {
  const vertices = new Map<string, Vertex>()
  let steps: Step[] = []
  const model = createModel((vertex, before) =>
    steps.push({ type: 'run', node: vertex.name, value: vertex.value, changed: vertex.isEffect || !Object.is(before, vertex.value) }))
  const read = (name: string) => model.read(vertices.get(name)!)
  const peek = (name: string) => vertices.get(name)!.value

  for (const { name, kind, value, run, watch } of scenario.nodes) {
    const body = () => (watch ? read(watch) : run!(read))
    vertices.set(name, kind === 'ref' ? model.ref(name, value) : kind === 'computed' ? model.computed(name, body) : model.effect(name, body))
  }

  const edges = () => [...vertices.values()].flatMap((vertex) => [...vertex.deps].map((dep): [string, string] => [dep.name, vertex.name]))

  const perform = (action: Scenario['actions'][number]): Step[] =>
    action.writes(peek).flatMap((writes) => {
      steps = []
      let marked: string[] = []
      model.batch(() => {
        for (const [name, value] of writes) {
          if (!Object.is(peek(name), value)) steps.push({ type: 'write', node: name, value })
          model.write(vertices.get(name)!, value)
        }
      }, () => {
        marked = [...vertices.values()].filter((vertex) => vertex.run && vertex.mark !== 'clean' && vertex.deps.size > 0).map((vertex) => vertex.name)
        if (marked.length > 0) steps.push({ type: 'mark', nodes: marked })
      })
      const skipped = marked.filter((name) => !steps.some((step) => step.type === 'run' && step.node === name))
      if (skipped.length > 0) steps.push({ type: 'skip', nodes: skipped })
      return steps
    })

  return {
    values: Object.fromEntries([...vertices].map(([name, vertex]) => [name, vertex.value])) as Record<string, any>,
    edges,
    perform,
  }
}
