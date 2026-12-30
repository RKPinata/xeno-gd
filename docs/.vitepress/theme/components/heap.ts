// Where strips come to rest when they are dropped one after another. Each looks
// for a low place, and leans on whatever is under it there.

export interface Rest { x: number; y: number; angle: number }
const CELL = 4

/** The middle of every strip, from the left edge and up from the floor, and how far it leans. */
export function heap(widths: number[], high: number, width: number): Rest[] {
  const top = new Array(Math.ceil(width / CELL) + 1).fill(0)
  return widths.map((wide, i) => {
    let best: Rest & { cost: number; from: number; slope: number } | undefined
    const cells = 2 * Math.round(wide / CELL / 2) + 1 // odd, so that its middle is between two of them
    for (let from = 1; from + cells < top.length - 1; from += 2) {
      // The strip lies on two points, one on either side of its middle.
      const middle = from + cells / 2
      let [height, slope] = [0, 0]
      for (let a = from; a <= middle; a++) {
        for (let b = Math.ceil(middle); b <= from + cells; b++) {
          const lean = (top[b] - top[a]) / ((b - a) * CELL)
          const at = top[a] + lean * (middle - a) * CELL
          if (at > height) [height, slope] = [at, lean]
        }
      }
      // The middle is a little better than the sides, and a lean than a wall.
      const lean = Math.abs(slope - [0.1, -0.12, 0.02][i % 3])
      const cost = height + Math.max(0, Math.abs(slope) - 0.24) * 900 + lean * 150 + Math.abs(middle * CELL - width / 2) * 0.12 + (Math.sin((i + 1) * 12.9 + from * 0.37) + 1) * high * 0.4
      if (!best || cost < best.cost) best = { cost, from, slope, x: middle * CELL, y: height + high / 2, angle: -Math.atan(slope) }
    }
    if (!best) return { x: wide / 2, y: high / 2, angle: 0 }
    const { from, slope, y } = best
    for (let cell = from; cell <= from + cells; cell++) top[cell] = Math.max(top[cell], y + high / 2 + 1 + slope * (cell - from - cells / 2) * CELL)
    return best
  })
}
