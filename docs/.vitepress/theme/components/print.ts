// Prints the creature: an ink and a ground, each with one deeper tone for its form.
//
// Light is drawn the way a woodcut does it, with lines that swell and shrink.
// They sit still on the screen, one width apart everywhere, and bend where the
// surface turns away from you. Body, shadow and outline all go through this one
// rule. The tones under the lines come from the page as well: no tone mapping, no
// reflections.
//
// One renderer draws for every canvas on the page, and only when a creature moves.

import * as THREE from 'three'
import { FALL, FLAT, LINE, NOSE, OPEN, REACH, SHUT, SPAN, TEMPLE, THICK, TILT } from './outline'

export interface Inks { ink: string; ground: string; shade: string; signal: string; deep: string; thin: string; night: boolean }

/** How a creature looks right now. Every number may be on its way to somewhere. */
export interface Pose {
  /** The middle and the height, in pixels of its canvas. */
  x: number
  y: number
  size: number
  /** How much ink it holds, from 0 to 1, and how much it held just before. */
  level: number
  was: number
  /** Which way it faces, in radians. 0 is towards you. */
  turn: number
  nod: number
  /** 0 stands, 1 is down. */
  fall: number
  /** 0 is shut, 1 is open. */
  eyes: number
  /** 1 while its eyes show that something just happened. */
  alert: number
  /** 1 while a line goes around its eyes: in signal, or in what stands out from the body. */
  asked: number
  pointed: number
  squash: number
  /** 0 is gone, 1 is there. */
  here: number
  /** How much of its form shows: at 0 it is the flat drawing of Specimen.vue, at 1 it has all its light and its shadow. */
  form: number
}

/** Where the light is: to the left, above and in front. */
const LIGHT = [-0.32, 0.9, 0.55]
/** The shadow goes straight back, so that it stays clear of what is drawn beside a creature. */
const BACK = 0.7
/** The lines of the print: how far apart, how steep, and how far they follow the surface. */
const PITCH = 6
const SLOPE = 0.6
const BEND = 0.4 // much more, and a line would turn back on itself

const surface = /* glsl */ `
  uniform float line;
  varying vec3 at;
  varying vec3 facing;
  void main() {
    at = position;
    facing = normalize(normalMatrix * normal);
    vec4 seen = modelViewMatrix * vec4(position, 1.0);
    if (line > 0.0) seen.xyz += facing * line; // a shadow is flat, and has no normals to follow
    gl_Position = projectionMatrix * seen;
  }`

const hatch = /* glsl */ `
  uniform float scale;
  // How much of a pixel the ink covers, where it should cover \`cover\` of the paper.
  float hatch(float cover, float rise) {
    vec2 p = gl_FragCoord.xy / scale;
    float phase = (dot(p, normalize(vec2(${SLOPE}, 1.0))) + rise * ${BEND}) / ${PITCH.toFixed(1)};
    float wide = max(fwidth(phase), 0.0001);
    float away = abs(fract(phase) - 0.5) * 2.0;
    float edge = (cover * (1.0 + wide * 2.0) - wide - away) / (2.0 * wide) + 0.5;
    return mix(clamp(edge, 0.0, 1.0), clamp(cover, 0.0, 1.0), smoothstep(0.35, 0.7, wide));
  }`

const body = /* glsl */ `
  uniform vec3 ink, ground, signal;
  uniform vec3 deep, thin; // the tone inside the ink, and on the body where the ink has gone
  uniform float night, level, was, eyes, alert, asked, pointed, unit, form;
  uniform mat3 normalMatrix;
  varying vec3 at;
  ${hatch}
  float step1(float edge, float x) { float w = fwidth(x) * 0.7; return smoothstep(edge - w, edge + w, x); }
  // Which way the surface faces, from the same two bars as shape() below: the
  // triangles are too coarse for lines as fine as these.
  vec4 bar(vec3 p, float side) {
    float t = clamp((p.x * side + p.y) * 0.5, ${(-REACH).toFixed(1)}, ${REACH.toFixed(1)});
    vec3 q = vec3(p.x - t * side, p.y - t, p.z / ${FLAT});
    float far = length(q);
    return vec4(q.xy / far, q.z / far / ${FLAT}, far);
  }
  vec3 normal(vec3 p) {
    vec4 a = bar(p, 1.0), b = bar(p, -1.0);
    float both = max(0.0, 4.0 - abs(a.w - b.w)) / 8.0;
    return a.w < b.w ? mix(a.xyz, b.xyz, both) : mix(b.xyz, a.xyz, both);
  }
  // A leaf between two points, as the overlap of two circles.
  float leaf(vec2 p, float open) {
    vec2 a = vec2(${(-TEMPLE[0]).toFixed(1)}, ${TEMPLE[1].toFixed(1)}), b = vec2(${(-NOSE[0]).toFixed(1)}, ${NOSE[1].toFixed(1)});
    vec2 along = normalize(b - a), q = p - (a + b) * 0.5;
    q = vec2(dot(q, along), abs(dot(q, vec2(-along.y, along.x))));
    float h = length(b - a) * 0.5, s = mix(${SHUT.toFixed(1)}, ${OPEN.toFixed(1)}, open);
    float r = (h * h + s * s) / (2.0 * s);
    return length(q + vec2(0.0, r - s)) - r;
  }
  void main() {
    vec3 facing = normalize(normalMatrix * normal(at));
    // How far a dome as thick as a limb would come forward here.
    float rise = 0.5 * facing.z * facing.z * unit;
    float light = clamp(dot(facing, normalize(vec3(${LIGHT.join(', ')}))), -0.3, 1.0);
    float lit = smoothstep(-0.1, 1.0, light);
    float h = at.y / ${SPAN.toFixed(1)} + 0.5;
    float full = level >= 1.0 ? 1.0 : level <= 0.0 ? 0.0 : 1.0 - step1(level, h); // or its tips would show the other
    float fresh = (1.0 - step1(max(level, was), h)) * step1(min(level, was), h) * step1(0.004, abs(level - was));
    float dark = mix(mix(1.15, 0.42, lit * lit), mix(0.40, 1.2, lit), night);
    float pale = mix(mix(0.42, -0.25, lit), mix(-0.2, 0.36, lit), night);
    pale -= (1.0 - night) * lit * (1.0 - smoothstep(0.0, 0.35, facing.z)); // or it leaves burrs on a bright edge
    // Its form comes in as lines that swell, from where there is most to show: solid ink opens, and bare skin fills.
    dark = mix(1.15, dark, form);
    pale = mix(-0.25, pale, form);
    float cover = mix(hatch(pale, rise), hatch(dark, rise), full);
    // Ink catches the light, and what glows falls into shade: whichever one the page is printed with.
    float toned = form * mix(lit * lit, 1.0 - lit, night), bare = form * mix(1.0 - lit, lit, night);
    vec3 color = mix(mix(ground, thin, bare * (1.0 - full)), mix(ink, deep, toned * full), cover);
    // What has just gone is red, with only enough ink on it to stay round.
    color = mix(color, mix(signal, ink, hatch(mix(-0.2, mix(0.3, -0.2, lit), form), rise)), fresh);
    // The eyes keep their look at any level: a hole with a rim of ink around it.
    if (facing.z > -0.2 && at.z > 0.0) {
      float d = leaf(vec2(-abs(at.x), at.y), eyes);
      float inside = 1.0 - step1(0.0, d);
      float rim = 1.0 - step1(mix(0.4, 1.5, eyes), d); // thinner when shut, or the line would be too heavy
      color = mix(color, ink, rim);
      color = mix(color, mix(mix(ink, ground, max(full, smoothstep(0.05, 0.2, eyes))), signal, alert), inside);
      float away = d * unit / ${THICK.toFixed(1)}; // in pixels
      // Close to the ink, which it needs to stand out: that is the rim, or the eye itself.
      float from = 3.0;
      float around = step1(from, away) * (1.0 - step1(from + ${LINE.toFixed(1)}, away));
      color = mix(color, mix(ink, ground, full), around * pointed);
      color = mix(color, signal, around * asked);
    }
    gl_FragColor = vec4(color, 1.0);
  }`

const flat = /* glsl */ `
  uniform vec3 color;
  uniform float cover;
  varying vec3 at;
  varying vec3 facing;
  ${hatch}
  void main() {
    float there = cover >= 1.0 ? 1.0 : hatch(cover, 0.0);
    if (there < 0.01) discard;
    gl_FragColor = vec4(color * there, there);
  }`

/** The logo with a body: every direction from its middle meets the surface once. */
function shape() {
  const geometry = new THREE.SphereGeometry(1, 144, 112)
  const [points, normals] = [geometry.attributes.position, geometry.attributes.normal]
  const bar = (x: number, y: number, z: number, side: number) => {
    const t = Math.max(-REACH, Math.min(REACH, (x * side + y) / 2))
    return Math.hypot(x - t * side, y - t, z) - THICK
  }
  // The distance to the two bars, with the corner where they meet rounded off.
  const distance = (x: number, y: number, z: number) => {
    const [a, b] = [bar(x, y, z / FLAT, 1), bar(x, y, z / FLAT, -1)]
    const near = Math.max(0, 4 - Math.abs(a - b)) / 4
    return Math.min(a, b) - near * near
  }
  const p = new THREE.Vector3()
  const n = new THREE.Vector3()
  for (let i = 0; i < points.count; i++) {
    p.fromBufferAttribute(points, i).normalize()
    let [low, high] = [0, 40]
    for (let step = 0; step < 22; step++) {
      const middle = (low + high) / 2
      if (distance(p.x * middle, p.y * middle, p.z * middle) < 0) low = middle
      else high = middle
    }
    p.multiplyScalar(low)
    const e = 0.05
    n.set(
      distance(p.x + e, p.y, p.z) - distance(p.x - e, p.y, p.z),
      distance(p.x, p.y + e, p.z) - distance(p.x, p.y - e, p.z),
      distance(p.x, p.y, p.z + e) - distance(p.x, p.y, p.z - e),
    ).normalize()
    points.setXYZ(i, p.x, p.y, p.z)
    normals.setXYZ(i, n.x, n.y, n.z)
  }
  return geometry
}

export function createPress() {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true })
  renderer.outputColorSpace = THREE.LinearSRGBColorSpace // the shaders write the page's colours as they are
  renderer.autoClear = false
  const camera = new THREE.OrthographicCamera(0, 1, 0, -1, -4000, 4000)
  const geometry = shape()

  // One creature, printed as often as there are poses.
  const shared = { scale: { value: 1 } }
  const color = () => ({ value: new THREE.Vector3() })
  const [ink, ground, signal, shade, deep, thin] = [color(), color(), color(), color(), color(), color()]
  const own = { night: { value: 0 }, level: { value: 0 }, was: { value: 0 }, eyes: { value: 0 }, alert: { value: 0 }, asked: { value: 0 }, pointed: { value: 0 }, unit: { value: 1 }, form: { value: 1 } }
  const skin = new THREE.ShaderMaterial({ vertexShader: surface, fragmentShader: body, uniforms: { ...shared, ...own, ink, ground, signal, deep, thin, line: { value: 0 } } })
  const outline = new THREE.ShaderMaterial({ vertexShader: surface, fragmentShader: flat, side: THREE.BackSide, uniforms: { ...shared, color: ink, cover: { value: 1 }, line: { value: LINE } } })
  const cast = new THREE.ShaderMaterial({ vertexShader: surface, fragmentShader: flat, side: THREE.DoubleSide, transparent: true, premultipliedAlpha: true, depthTest: false, uniforms: { ...shared, color: shade, cover: own.form, line: { value: 0 } } })

  const scene = new THREE.Scene()
  const root = new THREE.Group()
  const tipped = new THREE.Group()
  const turned = new THREE.Group()
  root.rotation.x = TILT
  scene.add(root.add(tipped.add(turned)))
  const figure = [new THREE.Mesh(geometry, outline), new THREE.Mesh(geometry, skin)]
  turned.add(...figure)
  const shadow = new THREE.Mesh(geometry, cast)
  shadow.matrixAutoUpdate = false
  root.add(shadow)
  scene.traverse((object) => { object.frustumCulled = false })

  // Slides every point back along the light, down to the floor.
  const floor = new THREE.Matrix4().set(1, 0, 0, 0, 0, 0, 0, 0, 0, -BACK, 1, 0, 0, 0, 0, 1)

  const place = (pose: Pose) => {
    const scale = (pose.size / SPAN) * Math.max(0.001, pose.here)
    const half = pose.size / 2
    root.position.set(pose.x, -(pose.y + half * Math.cos(TILT)), 0)
    root.scale.setScalar(scale)
    tipped.rotation.x = -FALL * pose.fall
    tipped.position.y = pose.fall * THICK * FLAT
    turned.position.y = (SPAN / 2) * (1 - pose.squash * 0.5)
    turned.rotation.set(pose.nod, pose.turn, 0)
    turned.scale.set(1 + pose.squash * 0.35, 1 - pose.squash * 0.5, 1 + pose.squash * 0.35)
    root.updateMatrixWorld(true)
    shadow.matrix.copy(root.matrixWorld).invert().multiply(turned.matrixWorld).premultiply(floor)
    shadow.matrixWorldNeedsUpdate = true
    own.unit.value = THICK * scale
    own.level.value = pose.level
    own.was.value = pose.was
    own.eyes.value = pose.eyes
    own.alert.value = pose.alert
    own.asked.value = pose.asked
    own.pointed.value = pose.pointed
    own.form.value = pose.form
  }

  const set = (target: { value: THREE.Vector3 }, hex: string) => {
    const number = parseInt(hex.slice(1), 16)
    target.value.set((number >> 16) / 255, ((number >> 8) & 255) / 255, (number & 255) / 255)
  }
  let [wide, high] = [0, 0]
  return {
    /** Prints the poses on a canvas that is `width` by `height` CSS pixels, and `room` more on every side. */
    print: (canvas: HTMLCanvasElement, width: number, height: number, poses: Pose[], inks: Inks, room = 0) => {
      const scale = Math.min(devicePixelRatio, 2)
      const [w, h] = [Math.round((width + 2 * room) * scale), Math.round((height + 2 * room) * scale)]
      if (w > wide || h > high) renderer.setSize((wide = Math.max(w, wide)), (high = Math.max(h, high)), false)
      if (canvas.width !== w || canvas.height !== h) Object.assign(canvas, { width: w, height: h })
      shared.scale.value = scale
      set(ink, inks.ink)
      set(ground, inks.ground)
      set(signal, inks.signal)
      set(shade, inks.shade)
      set(deep, inks.deep)
      set(thin, inks.thin)
      own.night.value = inks.night ? 1 : 0
      camera.left = -room
      camera.top = room
      camera.right = w / scale - room
      camera.bottom = room - h / scale
      camera.updateProjectionMatrix()
      renderer.setViewport(0, 0, w, h)
      renderer.setClearColor(0, 0)
      renderer.clear()
      // Every shadow first, so that none falls across a creature.
      for (const pass of ['shadow', 'figure']) {
        shadow.visible = pass === 'shadow'
        for (const part of figure) part.visible = pass === 'figure'
        for (const pose of poses) {
          if (pose.here < 0.01) continue
          place(pose)
          renderer.clearDepth()
          renderer.render(scene, camera)
        }
      }
      const context = canvas.getContext('2d')!
      context.clearRect(0, 0, w, h)
      context.drawImage(renderer.domElement, 0, high - h, w, h, 0, 0, w, h)
    },
    prepare: () => renderer.compileAsync(scene, camera),
    dispose: () => {
      geometry.dispose()
      for (const material of [skin, outline, cast]) material.dispose()
      renderer.dispose()
    },
  }
}
