// A small model of how the addon updates its graph, for the site's diagrams.
//
// A write marks everything downstream as possibly stale and queues the effects
// it reaches. Each effect then asks what it read whether that really changed,
// which recomputes only what has to be. Unlike the addon, which keeps linked
// lists and flags, this uses sets, and it reports what it does through `trace`.

type Mark = 'clean' | 'maybe' | 'stale'

export interface Vertex {
  name: string
  mark: Mark
  value: any
  deps: Set<Vertex>
  subs: Set<Vertex>
  run?: () => any
  isEffect: boolean
}

export function createModel(trace: (vertex: Vertex, before: any) => void = () => {}) {
  let active: Vertex | undefined
  let depth = 0
  const queue: Vertex[] = []

  const vertex = (name: string, value: any, run?: () => any, isEffect = false): Vertex =>
    ({ name, value, run, isEffect, mark: run ? 'stale' : 'clean', deps: new Set(), subs: new Set() })

  const unlink = (dep: Vertex, sub: Vertex) => {
    dep.subs.delete(sub)
    sub.deps.delete(dep)
    // A computed that nobody reads lets go of what it read, and starts afresh.
    if (dep.run && !dep.isEffect && dep.subs.size === 0) {
      dep.mark = 'stale'
      for (const input of [...dep.deps]) unlink(input, dep)
    }
  }

  /** Runs a computed or an effect, and learns anew what it depends on. */
  const evaluate = (sub: Vertex) => {
    const before = sub.value
    const old = new Set(sub.deps)
    const outer = active
    active = sub
    sub.deps = new Set()
    sub.mark = 'clean'
    sub.value = sub.run!()
    active = outer
    for (const dep of old) if (!sub.deps.has(dep)) { sub.deps.add(dep); unlink(dep, sub) }
    trace(sub, before)
    return !Object.is(before, sub.value)
  }

  /** Whether something that `sub` read has really changed. */
  const isStale = (sub: Vertex): boolean => {
    if (sub.mark !== 'maybe') return sub.mark === 'stale'
    for (const dep of sub.deps) {
      if (dep.run && isStale(dep) && evaluate(dep)) for (const reader of dep.subs) reader.mark = 'stale'
      if ((sub.mark as Mark) === 'stale') return true
    }
    sub.mark = 'clean'
    return false
  }

  const read = (dep: Vertex) => {
    if (dep.run && isStale(dep)) evaluate(dep)
    if (active) {
      active.deps.add(dep)
      dep.subs.add(active)
    }
    return dep.value
  }

  const spread = (dep: Vertex, mark: Mark) => {
    for (const sub of dep.subs) {
      const known = sub.mark !== 'clean'
      if (sub.mark !== 'stale') sub.mark = mark
      if (known) continue
      if (sub.isEffect) queue.push(sub)
      else spread(sub, 'maybe')
    }
  }

  const flush = () => {
    while (depth === 0 && queue.length > 0) {
      const next = queue.shift()!
      if (isStale(next)) evaluate(next)
    }
  }

  return {
    read,
    ref: (name: string, value: any) => vertex(name, value),
    computed: (name: string, run: () => any) => vertex(name, undefined, run),
    effect: (name: string, run: () => any) => {
      const made = vertex(name, undefined, run, true)
      evaluate(made)
      return made
    },
    write: (ref: Vertex, value: any) => {
      if (Object.is(ref.value, value)) return
      ref.value = value
      spread(ref, 'stale')
      flush()
    },
    batch: (fn: () => void, beforeFlush = () => {}) => {
      depth++
      fn()
      beforeFlush()
      depth--
      flush()
    },
    stop: (effect: Vertex) => {
      for (const dep of [...effect.deps]) unlink(dep, effect)
      effect.mark = 'clean'
    },
  }
}
