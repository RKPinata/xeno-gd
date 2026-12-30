// What <ReactiveGraph> can show. The kinds are state, derived values and
// listeners, under the names that the algorithm gives them. Every scenario is a real graph: the `run`
// functions execute in model.ts, and edges are read back from it. Positions are
// fractions of the drawing's width and height.

export type Kind = 'ref' | 'computed' | 'effect'
export type Read = (name: string) => any

export interface GraphNode {
  name: string
  kind: Kind
  at: [number, number]
  value?: any
  run?: (read: Read) => any
}

export interface Action {
  label: string
  code: string
  /** Each inner list is one flush: its writes share a batch. */
  writes: (read: Read) => [string, any][][]
}

export interface Scenario {
  height: number
  nodes: GraphNode[]
  actions: Action[]
}

export const scenarios: Record<string, Scenario> = {
  health: {
    height: 230,
    nodes: [
      { name: 'health', kind: 'ref', at: [0.13, 0.5], value: 100 },
      { name: 'is_dead', kind: 'computed', at: [0.5, 0.74], run: (read) => read('health') <= 0 },
      { name: '$Bar', kind: 'effect', at: [0.87, 0.24], run: (read) => read('health') },
      { name: '$Corpse', kind: 'effect', at: [0.87, 0.74], run: (read) => read('is_dead') },
    ],
    actions: [
      { label: 'Take 30 damage', code: 'health.value -= 30', writes: (read) => [[['health', Math.max(0, read('health') - 30)]]] },
      { label: 'Heal', code: 'health.value = 100', writes: () => [[['health', 100]]] },
    ],
  },
  equality: {
    height: 170,
    nodes: [
      { name: 'score', kind: 'ref', at: [0.13, 0.45], value: 80 },
      { name: 'rank', kind: 'computed', at: [0.5, 0.45], run: (read) => Math.floor(read('score') / 100) },
      { name: '$RankLabel', kind: 'effect', at: [0.87, 0.45], run: (read) => read('rank') },
    ],
    actions: [
      { label: 'Score 10 points', code: 'score.value += 10', writes: (read) => [[['score', read('score') + 10]]] },
      { label: 'Score 100 points', code: 'score.value += 100', writes: (read) => [[['score', read('score') + 100]]] },
    ],
  },
  branches: {
    height: 230,
    nodes: [
      { name: 'show_ammo', kind: 'ref', at: [0.16, 0.24], value: true },
      { name: 'ammo', kind: 'ref', at: [0.16, 0.74], value: 12 },
      { name: '$AmmoLabel', kind: 'effect', at: [0.82, 0.49], run: (read) => (read('show_ammo') ? read('ammo') : 'hidden') },
    ],
    actions: [
      { label: 'Toggle show_ammo', code: 'show_ammo.value = not show_ammo.value', writes: (read) => [[['show_ammo', !read('show_ammo')]]] },
      { label: 'Fire', code: 'ammo.value -= 1', writes: (read) => [[['ammo', read('ammo') > 0 ? read('ammo') - 1 : 12]]] },
    ],
  },
  diamond: {
    height: 250,
    nodes: [
      { name: 'width', kind: 'ref', at: [0.13, 0.24], value: 4 },
      { name: 'height', kind: 'ref', at: [0.13, 0.74], value: 3 },
      { name: 'area', kind: 'computed', at: [0.5, 0.24], run: (read) => read('width') * read('height') },
      { name: 'perimeter', kind: 'computed', at: [0.5, 0.74], run: (read) => 2 * (read('width') + read('height')) },
      { name: '$Info', kind: 'effect', at: [0.87, 0.49], run: (read) => `${read('area')}, ${read('perimeter')}` },
    ],
    actions: [
      { label: 'Widen', code: 'width.value += 1', writes: (read) => [[['width', (read('width') % 9) + 1]]] },
      { label: 'Heighten', code: 'height.value += 1', writes: (read) => [[['height', (read('height') % 9) + 1]]] },
    ],
  },
  batch: {
    height: 230,
    nodes: [
      { name: 'hp', kind: 'ref', at: [0.13, 0.24], value: 100 },
      { name: 'shield', kind: 'ref', at: [0.13, 0.74], value: 50 },
      { name: 'total', kind: 'computed', at: [0.5, 0.49], run: (read) => read('hp') + read('shield') },
      { name: '$Total', kind: 'effect', at: [0.87, 0.49], run: (read) => read('total') },
    ],
    actions: [
      { label: 'Two writes', code: 'hp.value -= 10; shield.value -= 5', writes: (read) => [[['hp', read('hp') > 10 ? read('hp') - 10 : 100]], [['shield', read('shield') > 5 ? read('shield') - 5 : 50]]] },
      { label: 'Two writes in a batch', code: 'X.batch(func(): …)', writes: (read) => [[['hp', read('hp') > 10 ? read('hp') - 10 : 100], ['shield', read('shield') > 5 ? read('shield') - 5 : 50]]] },
    ],
  },
}
