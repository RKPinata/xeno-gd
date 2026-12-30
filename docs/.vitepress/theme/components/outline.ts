// Where the parts of the creature are on the page, in pixels. print.ts draws it in
// 3D from the same numbers, so what points at a part, or goes around it, fits.

// The logo's own numbers: two bars that cross, 36 apart at their ends and 21 thick.
export const REACH = 18
export const THICK = 10.5
export const FLAT = 0.8 // the creature is a little thinner than it is wide
export const FRONT = THICK * FLAT // how far its face is in front of its middle
export const SPAN = 2 * (REACH + THICK)
export const TILT = 0.3 // how far down we look at it, in radians
export const FALL = 1.2 // how far back it tips when it is down
/** The width of the creature's outline, and of every line that is drawn on the page. */
export const LINE = 2.5

export type Point = [x: number, y: number]
export interface Place { x: number; y: number; size: number; turn?: number; down?: boolean }

/** Where a point of the creature is, given in the logo's units from its middle. */
export const project = ({ x, y, size, turn = 0, down = false }: Place, [right, up, front = 0]: number[]): Point => {
  const lean = TILT - (down ? FALL : 0)
  const near = front * Math.cos(turn) - right * Math.sin(turn)
  // It tips around its feet, so its middle comes down.
  const middle = (SPAN / 2) * (Math.cos(lean) - Math.cos(TILT)) + (down ? FRONT * Math.cos(TILT) : 0)
  return [
    x + (size / SPAN) * (right * Math.cos(turn) + front * Math.sin(turn)),
    y - (size / SPAN) * (middle + up * Math.cos(lean) - near * Math.sin(lean)),
  ]
}

const round = (value: number) => Math.round(value * 10) / 10
export const pathOf = (points: Point[]) => `M${points.map((point) => point.map(round).join(' ')).join('L')}`

/** Pulls a line tight, so that it goes around what is on its left and never dips into it. */
export const taut = (points: Point[]) => {
  const kept: Point[] = []
  for (const [x, y] of points) {
    while (kept.length > 1) {
      const [[ax, ay], [bx, by]] = kept.slice(-2)
      if ((bx - ax) * (y - by) < (by - ay) * (x - bx)) break
      kept.pop()
    }
    kept.push([x, y])
  }
  return kept
}

/** The line that goes around a creature, `gap` pixels away from it, or inside it if that is negative. */
export function outlineOf(place: Place, gap: number) {
  const unit = place.size / SPAN
  const radius = (THICK - (place.down ? 0.7 : 0.2)) * unit // it is not quite round, and shows it when it is down
  const [x, y] = project(place, [0, 0])
  const ends = { topLeft: project(place, [-REACH, REACH]), topRight: project(place, [REACH, REACH]), bottomLeft: project(place, [-REACH, -REACH]), bottomRight: project(place, [REACH, -REACH]) }
  const bar = ([px, py]: Point, [ax, ay]: Point, [bx, by]: Point) => {
    const [dx, dy] = [bx - ax, by - ay]
    const t = Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return Math.hypot(px - ax - t * dx, py - ay - t * dy) - radius
  }
  const distance = (point: Point) => {
    const [a, b] = [bar(point, ends.topLeft, ends.bottomRight), bar(point, ends.topRight, ends.bottomLeft)]
    const near = Math.max(0, 4 * unit - Math.abs(a - b)) / (4 * unit)
    return Math.min(a, b) - near * near * unit
  }
  /** The point in a direction: 0 is up, and it goes around clockwise. */
  const at = (angle: number): Point => {
    let [low, high] = [0, place.size + gap]
    const point = (far: number): Point => [x + Math.sin(angle) * far, y - Math.cos(angle) * far]
    for (let step = 0; step < 24; step++) {
      const middle = (low + high) / 2
      if (distance(point(middle)) < gap) low = middle
      else high = middle
    }
    return point(low)
  }
  /** The direction of the highest or lowest point of an arm or a foot. */
  const tip = (end: keyof typeof ends) => {
    const [px, py] = ends[end]
    return Math.atan2(px - x, y - (py + (end.startsWith('top') ? -1 : 1) * (radius + gap)))
  }
  return {
    at,
    tip,
    /** The direction of the point that is this high on the page, on one of its sides. */
    level: (y: number, side: 'Left' | 'Right') => {
      let [low, high] = [tip(`top${side}`), tip(`bottom${side}`)]
      for (let step = 0; step < 24; step++) {
        const middle = (low + high) / 2
        if (at(middle)[1] < y) low = middle
        else high = middle
      }
      return low
    },
    /** All the points from one direction to another. */
    walk: (from: number, to: number): Point[] => {
      const count = Math.max(2, Math.ceil(Math.abs(to - from) / 0.035))
      return Array.from({ length: count + 1 }, (_, i) => at(from + ((to - from) * i) / count))
    },
  }
}
