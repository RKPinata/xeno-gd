// Prints a strip of creatures out of separate marks, one for every update that
// fits in a frame. The strip is worked out here, mark by mark, rather than by the
// shader in print.ts, because what is on show is how many marks there are.
//
// The shape, the light and the lines are the ones of print.ts.

import { FALL, FLAT, REACH, SPAN, THICK, TILT, type Place } from './outline'

const LIGHT = [-0.29, 0.815, 0.498]
const ANGLE = Math.atan(0.6) // how steep the lines are
const GROUND = 0.09 // how much ink the empty paper gets
const clamp = (value: number, low: number, high: number) => Math.max(low, Math.min(high, value))
const smooth = (low: number, high: number, value: number) => {
  const t = clamp((value - low) / (high - low), 0, 1)
  return t * t * (3 - 2 * t)
}
type Vector = [number, number, number]
const aroundX = ([x, y, z]: Vector, angle: number): Vector => [x, y * Math.cos(angle) - z * Math.sin(angle), y * Math.sin(angle) + z * Math.cos(angle)]
const aroundY = ([x, y, z]: Vector, angle: number): Vector => [x * Math.cos(angle) + z * Math.sin(angle), y, z * Math.cos(angle) - x * Math.sin(angle)]

/** How far a point is from one of the two bars, and which way that is. */
const bar = ([x, y, z]: Vector, side: number) => {
  const t = clamp((x * side + y) / 2, -REACH, REACH)
  const to: Vector = [x - t * side, y - t, z / FLAT]
  return { to, far: Math.hypot(...to) }
}
const distance = (p: Vector) => {
  const [a, b] = [bar(p, 1).far, bar(p, -1).far]
  const near = Math.max(0, 4 - Math.abs(a - b)) / 4
  return Math.min(a, b) - THICK - near * near
}
const normal = (p: Vector): Vector => {
  const [a, b] = [bar(p, 1), bar(p, -1)]
  const share = a.far < b.far ? Math.max(0, 4 - (b.far - a.far)) / 8 : 1 - Math.max(0, 4 - (a.far - b.far)) / 8
  const mixed = a.to.map((one, i) => (one / a.far) * (1 - share) + (b.to[i] / b.far) * share) as Vector
  mixed[2] /= FLAT
  const length = Math.hypot(...mixed)
  return mixed.map((one) => one / length) as Vector
}

/** Where a ray meets the creature, in its own units, or nothing. */
const meet = (from: Vector, along: Vector): Vector | undefined => {
  let far = 0
  for (let step = 0; step < 40 && far < 140; step++) {
    const p: Vector = [from[0] + along[0] * far, from[1] + along[1] * far, from[2] + along[2] * far]
    const left = distance(p)
    if (left < 0.05) return p
    far += Math.max(left * 0.8, 0.05)
  }
}

/** How much ink a creature, or its shadow, puts on a point of the page. */
function inkOf({ x, y, size, turn = 0, down = false }: Place, px: number, py: number, night: boolean) {
  const unit = size / SPAN
  const lean = down ? FALL : 0
  const foot = y + (size / 2) * Math.cos(TILT)
  // From the page to where the creature stands, and from there into the creature.
  const stand = (p: Vector) => aroundX(p, -TILT)
  const inside = ([a, b, c]: Vector, isPoint: boolean) => {
    const [d, e, f] = aroundX([a, b - (isPoint && down ? THICK * FLAT : 0), c], lean)
    return aroundY([d, e - (isPoint ? SPAN / 2 : 0), f], -turn)
  }
  const from = stand([(px - x) / unit, (foot - py) / unit, 60])
  const along = stand([0, 0, -1])
  const at = meet(inside(from, true), inside(along, false))
  if (at) {
    const facing = aroundX(aroundX(aroundY(normal(at), turn), -lean), TILT)
    const light = facing[0] * LIGHT[0] + facing[1] * LIGHT[1] + facing[2] * LIGHT[2]
    const lit = smooth(-0.1, 1, light)
    return night ? 0.4 + 0.8 * lit : 1.15 - 0.73 * lit * lit
  }
  const floor = -from[1] / along[1]
  const ground: Vector = [from[0] + along[0] * floor, 0, from[2] + along[2] * floor]
  return meet(inside(ground, true), inside(LIGHT as Vector, false)) ? 0.55 : 0
}

/** Prints the strip on a canvas of `width` by `height` CSS pixels, in exactly `count` marks.
 * The `holes`, a path, are cut out of them: that is where its eyes are. */
export function engrave(canvas: HTMLCanvasElement, width: number, height: number, places: Place[], holes: string, count: number, color: string, night: boolean) {
  const scale = Math.max(2, devicePixelRatio)
  Object.assign(canvas, { width: Math.round(width * scale), height: Math.round(height * scale) })
  const context = canvas.getContext('2d')!
  const area = (width * height) / count
  const pitch = Math.sqrt(area * 1.35) // a mark is a little shorter than its line is wide
  const long = area / pitch
  const [cos, sin] = [Math.cos(ANGLE), Math.sin(ANGLE)]
  context.setTransform(scale * cos, scale * sin, -scale * sin, scale * cos, 0, 0)
  context.fillStyle = color
  for (let v = -width * sin; v < height * cos; v += pitch) {
    for (let u = 0; u < width * cos + height * sin; u += long) {
      const [x, y] = [u * cos - v * sin, u * sin + v * cos]
      if (x < 0 || x > width || y < 0 || y > height) continue
      let ink = 0
      for (const place of places) if (Math.abs(x - place.x) < place.size) ink = Math.max(ink, inkOf(place, x, y, night))
      const wide = Math.min(1, Math.max(GROUND, ink)) * pitch
      context.fillRect(u, v - wide / 2, long * 0.8, wide)
    }
  }
  context.setTransform(scale, 0, 0, scale, 0, 0)
  context.globalCompositeOperation = 'destination-out'
  context.fill(new Path2D(holes))
}
