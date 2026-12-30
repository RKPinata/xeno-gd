// A small graph for each picture on the home page, run by the model.
//
// Nothing here decides what a picture shows. A picture follows `view`, which is
// filled in by listeners and by what the model says it ran.

import { reactive } from 'vue'
import { createModel, type Vertex } from './model'

/** One write, with what ran because of it and whose value or work changed. */
export interface Entry { id: number; ran: string[]; changed: string[]; isNew: boolean }
export const COLUMNS = 28 // how many writes a tape shows

export function createLive(start: number) {
  const view = reactive({
    health: start,
    /** Whether the reader has changed anything yet. */
    touched: false,
    writes: 0,
    runs: {} as Record<string, number>,
    log: [] as Entry[],
  })
  let entry: Entry | undefined
  const model = createModel((vertex, before) => {
    if (!entry) return
    entry.ran.push(vertex.name)
    if (!vertex.isEffect && Object.is(before, vertex.value)) return
    entry.changed.push(vertex.name)
    view.runs[vertex.name] = (view.runs[vertex.name] ?? 0) + 1
  })
  const health = model.ref('health', start)
  model.effect('page', () => { view.health = model.read(health) })

  const write = (value: number) => {
    const next = Math.round(Math.max(0, Math.min(100, value)))
    if (next === view.health) return
    entry = { id: view.writes++, ran: ['health'], changed: ['health'], isNew: view.touched }
    model.write(health, next)
    view.log = [...view.log, entry].slice(-COLUMNS)
    entry = undefined
  }

  return {
    view,
    health,
    read: model.read,
    derived: model.computed,
    sync: model.effect,
    stop: model.stop,
    /** Like X.on_change: the source is tracked, the first value is not a change. */
    onChange: (name: string, source: () => any, callback: (now: any) => void = () => {}) => {
      const value = model.computed(`${name} source`, source)
      let started = false
      const listener: Vertex = model.effect(name, () => {
        const now = model.read(value)
        if (started) callback(now)
        started = true
      })
      return listener
    },
    /** Writes from before the reader came, so that there is something to see. */
    rehearse: (...values: number[]) => values.forEach(write),
    write: (value: number) => {
      view.touched = true
      write(value)
    },
  }
}
