// A line that hangs. One end is fixed, and the other as well until it is let go.
// It is a row of points that fall, pulled back again and again to where each is
// as far from the next as it was made.

import { onBeforeUnmount, onMounted, ref } from 'vue'
import type { Point } from './outline'

const COUNT = 26
const FALL = 2600 // px per second, each second
const STEP = 1 / 120 // seconds
const CALM = 0.06 // how much of the way to where it rests it is drawn in each step, once it has swung for a second

export interface Ends { from: Point; to?: Point; floor: number; wall: number; long: number }

export function useRope(ends: () => Ends) {
  const points = ref<Point[]>([])
  let old: Point[] = []
  let rest: Point[] = []
  let age = 0 // seconds since its ends moved
  let handle = 0
  let last = 0
  let quiet = 0
  let still = false

  /** Moves it on by one step, and says how far its fastest point went. */
  const step = () => {
    const { from, to, floor, wall, long } = ends()
    // Loose, it is no longer than there is room for on the floor.
    const part = (to ? long : Math.min(long, floor - from[1] + 0.8 * (wall - from[0]))) / (COUNT - 1)
    const now = points.value
    const next = now.map(([x, y], i): Point => {
      const isDown = y > floor - 1
      return [x + (x - old[i][0]) * (isDown ? 0.6 : 0.985), y + (y - old[i][1]) * 0.985 + FALL * STEP * STEP]
    })
    // A loose end that is down rolls away, so that the line lies straight.
    if (!to && next[COUNT - 1][1] > floor - 1) next[COUNT - 1][0] += 0.4
    for (let turn = 0; turn < 40; turn++) {
      next[0] = [...from]
      if (to) next[COUNT - 1] = [...to]
      for (let i = 1; i < COUNT; i++) {
        const [a, b] = [next[i - 1], next[i]]
        const [dx, dy] = [b[0] - a[0], b[1] - a[1]]
        const far = Math.hypot(dx, dy) || 1
        const pull = (far - part) / far / 2
        next[i - 1] = [a[0] + dx * pull, a[1] + dy * pull]
        next[i] = [Math.min(wall, b[0] - dx * pull), Math.min(floor, b[1] - dy * pull)]
        // Loose, it only ever goes away from where it is fixed, so it cannot fold.
        if (!to) next[i][0] = Math.max(next[i][0], next[i - 1][0])
      }
    }
    next[0] = [...from]
    if (to) {
      next[COUNT - 1] = [...to]
      // Left to itself, it could stay in a knot where its two ends are nearly above each other.
      const share = CALM * Math.min(1, (age += STEP))
      rest.forEach(([x, y], i) => { next[i] = [next[i][0] + (x - next[i][0]) * share, next[i][1] + (y - next[i][1]) * share] })
    }
    old = now
    points.value = next
    return Math.max(...next.map((point, i) => Math.hypot(point[0] - now[i][0], point[1] - now[i][1])))
  }
  /** How it hangs between its two ends: in a catenary. */
  const hung = (): Point[] => {
    const { from, to = from, long, floor } = ends() // loose, it falls from there
    const side = Math.sign(to[0] - from[0]) || 1
    const wide = Math.max(1, Math.abs(to[0] - from[0]))
    const rise = from[1] - to[1]
    const length = Math.max(long, 1.001 * Math.hypot(wide, rise))
    const ratio = Math.sqrt(length ** 2 - rise ** 2) / wide
    let [low, high] = [0.0001, 20]
    for (let i = 0; i < 40; i++) {
      const middle = (low + high) / 2
      if (Math.sinh(middle) / middle < ratio) low = middle
      else high = middle
    }
    const bend = wide / 2 / low
    const start = Math.atanh(rise / length) * bend - wide / 2 // from its lowest point
    return Array.from({ length: COUNT }, (_, i) => {
      const at = Math.asinh(Math.sinh(start / bend) + (length * i) / (COUNT - 1) / bend)
      return [from[0] + side * (at * bend - start), Math.min(floor, from[1] - (Math.cosh(at) - Math.cosh(start / bend)) * bend)]
    })
  }
  const tie = () => { points.value = old = rest = hung() }
  /** Puts it where it comes to rest, without showing the way there. */
  const settle = () => {
    if (ends().to) return tie()
    for (let i = 0; i < 600; i++) if (step() < 0.02 && i > 60) break
  }
  const loop = (time: number) => {
    let left = Math.min(0.05, (time - last) / 1000)
    last = time
    let far = 0
    for (; left > 0; left -= STEP) far = Math.max(far, step())
    quiet = far < 0.04 ? quiet + 1 : 0
    handle = quiet > 10 ? 0 : requestAnimationFrame(loop)
  }
  tie()
  onMounted(() => { still = matchMedia('(prefers-reduced-motion: reduce)').matches })
  onBeforeUnmount(() => cancelAnimationFrame(handle))
  return {
    points,
    /** Hangs it up in a new place. */
    hang: () => { tie(); if (!ends().to) settle() },
    /** Its ends have moved: it follows, or is there at once. */
    move: () => {
      if (still) return settle()
      rest = hung()
      age = 0
      if (!handle) { last = performance.now(); quiet = 0; handle = requestAnimationFrame(loop) }
    },
  }
}

/** A smooth line through the points. */
export const curveOf = (points: Point[]) => {
  const round = (value: number) => Math.round(value * 10) / 10
  const bends = points.slice(1, -1).map(([x, y], i) => {
    const [nx, ny] = points[i + 2]
    return `Q${round(x)} ${round(y)} ${round((x + nx) / 2)} ${round((y + ny) / 2)}`
  })
  const end = points.at(-1)!
  return `M${points[0].map(round).join(' ')}${bends.join('')}L${end.map(round).join(' ')}`
}
