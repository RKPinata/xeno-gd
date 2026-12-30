// The machine on the home page: a small reactive graph as a thing you can touch.
//
// The graph is real. model.ts decides what runs, and this file shows it: a write
// sends a pulse down each tube, and whatever ran reacts when it arrives.
// Shapes mean the same as in every other diagram: a round base is a ref, a
// square one a computed value, a hexagonal one an effect.

import * as THREE from 'three'
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js'
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js'
import { createModel } from './model'

export type Part = 'health' | 'is_dead' | 'bar' | 'enemy'
export interface Report {
  health: number
  dead: boolean
  freed: boolean
  runs: Record<Part, number>
}
interface Options {
  canvas: HTMLCanvasElement
  still: boolean
  onReport: (report: Report) => void
  /** Called on every frame with where each part's label belongs, in pixels. */
  onPlace: (places: Record<Part | 'ball', [x: number, y: number]>) => void
  /** The part of the canvas that the machine may fill, in pixels: left, top, right, bottom. */
  frame: () => [number, number, number, number]
}

const CORAL = 0xff6a4d
const INK = 0x10231f
const ACID = 0xd7f04a
const TRAVEL = 0.22 // seconds a pulse needs

const AT = {
  health: new THREE.Vector3(-3.7, 0, 0.9),
  is_dead: new THREE.Vector3(-0.9, 0, 2.3),
  bar: new THREE.Vector3(-0.3, 0, -2.3),
  enemy: new THREE.Vector3(3, 0, 0.1),
}
// For each part of the story: from where the camera looks, in degrees around and
// above, and which parts it must show. How far away that is depends on the screen.
const VIEWS: { around: number; above: number; show: Part[] }[] = [
  { around: 7, above: 20, show: ['health', 'is_dead', 'bar', 'enemy'] },
  { around: -8, above: 13, show: ['health'] },
  { around: 16, above: 17, show: ['health', 'is_dead'] },
  { around: 34, above: 13, show: ['health', 'is_dead', 'bar', 'enemy'] },
  { around: -26, above: 31, show: ['health', 'is_dead', 'bar', 'enemy'] },
]
// Half the width and the height that each part takes up, with its label.
const ROOM: Record<Part, [number, number]> = { health: [1, 3.3], is_dead: [1.3, 2], bar: [1, 3.7], enemy: [1.9, 3.2] }
const LOW = 0.62
const HIGH = 2.75
const heightOf = (health: number) => LOW + (HIGH - LOW) * (health / 100)

/** A value that swings towards its target. */
class Spring {
  speed = 0
  constructor(public now: number, public target = now, private stiffness = 170, private damping = 15) {}
  step(delta: number) {
    this.speed += ((this.target - this.now) * this.stiffness - this.speed * this.damping) * delta
    return (this.now += this.speed * delta)
  }
}

export function createMachine({ canvas, still, onReport, onPlace, frame }: Options) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true })
  renderer.shadowMap.enabled = true
  renderer.shadowMap.type = THREE.PCFShadowMap
  renderer.toneMapping = THREE.NoToneMapping
  const scene = new THREE.Scene()
  const camera = new THREE.PerspectiveCamera(20, 1, 1, 200)
  const environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.03).texture
  scene.environment = environment

  const sun = new THREE.DirectionalLight(0xffffff, 1.3)
  sun.position.set(-4, 9, 6)
  sun.castShadow = true
  sun.shadow.mapSize.set(2048, 2048)
  sun.shadow.radius = 7
  sun.shadow.normalBias = 0.03
  Object.assign(sun.shadow.camera, { left: -9, right: 9, top: 8, bottom: -8, near: 1, far: 26 })
  scene.add(sun, new THREE.HemisphereLight(0xffffff, 0xf2f8d0, 0.4))

  const clay = (color: number, extra = {}) => new THREE.MeshPhysicalMaterial({ color, roughness: 0.42, clearcoat: 0.6, clearcoatRoughness: 0.25, envMapIntensity: 0.3, ...extra })
  const skin = clay(INK)
  const eyeSkin = new THREE.MeshBasicMaterial({ color: ACID })
  const base = clay(0xeef4cf, { clearcoat: 0.2, roughness: 0.7 })
  const wire = clay(INK, { clearcoat: 0, roughness: 0.8 })
  const coral = clay(CORAL, { emissive: CORAL, emissiveIntensity: 0.22 })
  const glass = new THREE.MeshPhysicalMaterial({ color: 0xffffff, transparent: true, opacity: 0.24, roughness: 0.05, clearcoat: 1, depthWrite: false })
  const shade = new THREE.ShadowMaterial({ opacity: 0.26, color: INK })

  const floor = new THREE.Mesh(new THREE.PlaneGeometry(60, 60).rotateX(-Math.PI / 2), shade)
  floor.receiveShadow = true
  scene.add(floor)

  const mesh = (geometry: THREE.BufferGeometry, material: THREE.Material, parent: THREE.Object3D, shadow = true) => {
    const made = new THREE.Mesh(geometry, material)
    made.castShadow = shadow
    made.receiveShadow = true
    parent.add(made)
    return made
  }
  const place = (part: Part) => {
    const group = new THREE.Group()
    group.position.copy(AT[part])
    scene.add(group)
    return group
  }
  /** A base in the shape of its kind, with soft edges. */
  const plinth = (corners: number, radius: number, parent: THREE.Object3D) => {
    const shape = new THREE.Shape()
    if (corners > 12) shape.absarc(0, 0, radius, 0, Math.PI * 2)
    else {
      const turn = corners === 4 ? Math.PI / 4 : 0
      const round = corners === 4 ? 0.24 : 0.14
      const points = Array.from({ length: corners }, (_, i) => new THREE.Vector2(radius * Math.cos(turn + (i / corners) * Math.PI * 2), radius * Math.sin(turn + (i / corners) * Math.PI * 2)))
      points.forEach((point, i) => {
        const before = points[(i + corners - 1) % corners].clone().lerp(point, 1 - round)
        const after = point.clone().lerp(points[(i + 1) % corners], round)
        if (i === 0) shape.moveTo(before.x, before.y)
        else shape.lineTo(before.x, before.y)
        shape.quadraticCurveTo(point.x, point.y, after.x, after.y)
      })
      shape.closePath()
    }
    const geometry = new THREE.ExtrudeGeometry(shape, { depth: 0.16, bevelSize: 0.06, bevelThickness: 0.06, bevelSegments: 5, curveSegments: 40 })
    return mesh(geometry.rotateX(-Math.PI / 2).translate(0, 0.06, 0), base, parent)
  }

  // --- health: a ball on a pole ----------------------------------------------
  const healthPart = place('health')
  const healthBase = plinth(64, 0.78, healthPart)
  mesh(new THREE.CapsuleGeometry(0.085, HIGH - LOW + 0.7, 6, 20).translate(0, (HIGH + LOW) / 2, 0), wire, healthPart)
  const ball = mesh(new THREE.SphereGeometry(0.46, 48, 32), coral, healthPart)

  // --- is_dead: a cube that turns over when its answer changes ---------------
  const deadPart = place('is_dead')
  const deadBase = plinth(4, 1.12, deadPart)
  const cube = new THREE.Group()
  cube.position.y = 1.08
  deadPart.add(cube)
  const cubeMesh = mesh(new RoundedBoxGeometry(1.16, 1.16, 1.16, 6, 0.2), skin, cube)
  const face = (word: string, turned: boolean) => {
    const drawing = document.createElement('canvas')
    drawing.width = drawing.height = 256
    const context = drawing.getContext('2d')!
    context.font = '76px "Bagel Fat One"'
    context.textAlign = 'center'
    context.fillStyle = '#ffffff'
    context.fillText(word, 128, 150)
    const texture = new THREE.CanvasTexture(drawing)
    texture.anisotropy = 8
    const material = new THREE.MeshBasicMaterial({ map: texture, transparent: true, color: turned ? CORAL : ACID })
    const plane = new THREE.Mesh(new THREE.PlaneGeometry(1.05, 1.05), material)
    // Opposite faces, so that half a turn swaps the answer.
    plane.position.z = turned ? -0.586 : 0.586
    if (turned) plane.rotation.x = Math.PI
    cube.add(plane)
    return material
  }
  const falseFace = face('false', false)
  const trueFace = face('true', true)

  // --- $Bar: a glass tube that fills up --------------------------------------
  const barPart = place('bar')
  const barBase = plinth(6, 0.92, barPart)
  const TUBE = 2.3
  mesh(new THREE.CapsuleGeometry(0.34, TUBE, 12, 32).translate(0, TUBE / 2 + 0.66, 0), glass, barPart, false).renderOrder = 2
  const fluid = mesh(new THREE.CylinderGeometry(0.235, 0.235, 1, 32).translate(0, 0.5, 0), coral, barPart)
  fluid.position.y = 0.6
  const cap = mesh(new THREE.SphereGeometry(0.235, 32, 16), coral, barPart)
  mesh(new THREE.SphereGeometry(0.235, 32, 16), coral, barPart).position.y = 0.6

  // --- $Enemy: the X ---------------------------------------------------------
  const enemyPart = place('enemy')
  const enemyBase = plinth(6, 1.75, enemyPart)
  const enemy = new THREE.Group()
  enemy.position.y = 0.3
  enemyPart.add(enemy)
  const head = new THREE.Group()
  head.position.y = 1.42
  enemy.add(head)
  // The logo, thickened: two round bars that cross.
  const body = new THREE.Shape()
  const [reach, half] = [0.93, 0.44]
  const corner = half * Math.SQRT2
  ;[0, 1, 2, 3].forEach((i) => {
    const angle = Math.PI / 4 + (i * Math.PI) / 2
    const [cx, cy] = [Math.cos(angle) * reach, Math.sin(angle) * reach]
    const inner = angle - Math.PI / 4
    if (i === 0) body.moveTo(Math.cos(inner) * corner, Math.sin(inner) * corner)
    else body.lineTo(Math.cos(inner) * corner, Math.sin(inner) * corner)
    body.absarc(cx, cy, half, angle - Math.PI / 2, angle + Math.PI / 2, false)
  })
  body.closePath()
  mesh(new THREE.ExtrudeGeometry(body, { depth: 0.26, bevelSize: 0.13, bevelThickness: 0.24, bevelSegments: 14, bevelOffset: -0.08, curveSegments: 28 }).translate(0, 0, -0.13), skin, head)
  const eyes = [1, -1].map((side) => {
    const shape = new THREE.Shape()
    const s = side * 0.037
    const at = (x: number, y: number): [number, number] => [(x - 18.2) * s, (20.8 - y) * 0.037]
    shape.moveTo(...at(10.5, 14))
    shape.bezierCurveTo(...at(18, 13.5), ...at(25, 19), ...at(26, 28))
    shape.bezierCurveTo(...at(18, 28.5), ...at(11, 23), ...at(10.5, 14))
    const eye = new THREE.Mesh(new THREE.ExtrudeGeometry(shape, { depth: 0.04, bevelSize: 0.02, bevelThickness: 0.03, bevelSegments: 4 }), eyeSkin)
    eye.position.set(side * -0.51, 0.44, 0.375)
    head.add(eye)
    return eye
  })

  // --- tubes and pulses ------------------------------------------------------
  const tube = (from: Part, to: Part, bend: [number, number]) => {
    const [a, b] = [AT[from], AT[to]]
    const y = 0.09
    const curve = new THREE.QuadraticBezierCurve3(new THREE.Vector3(a.x, y, a.z), new THREE.Vector3(bend[0], y, bend[1]), new THREE.Vector3(b.x, y, b.z))
    const geometry = new THREE.TubeGeometry(curve, 72, 0.075, 12)
    const line = mesh(geometry, wire, scene)
    return { curve, line, count: geometry.index!.count, length: new Spring(1, 1, 60, 15) }
  }
  const tubes = {
    bar: tube('health', 'bar', [-3.3, -2.4]),
    is_dead: tube('health', 'is_dead', [-3.0, 2.6]),
    enemy: tube('is_dead', 'enemy', [1.6, 2.6]),
  }
  type Wire = keyof typeof tubes
  const pulses = Array.from({ length: 36 }, () => {
    const drop = mesh(new THREE.SphereGeometry(0.17, 20, 14), coral, scene, false)
    drop.visible = false
    return { drop, wire: 'bar' as Wire, time: 0 }
  })
  const lastPulse: Partial<Record<Wire, number>> = {}
  let clock = 0
  const later: { at: number; run: () => void }[] = []
  const after = (delay: number, run: () => void) => later.push({ at: clock + delay, run })
  const send = (wire: Wire, arrive: () => void) => {
    after(TRAVEL, arrive)
    if (clock - (lastPulse[wire] ?? -1) < 0.07) return
    const free = pulses.find((pulse) => !pulse.drop.visible)
    if (!free) return
    lastPulse[wire] = clock
    Object.assign(free, { wire, time: 0 })
    free.drop.visible = true
  }

  // --- bits that fly off when the enemy is freed -----------------------------
  const bits = Array.from({ length: 26 }, () => {
    const bit = mesh(new THREE.SphereGeometry(1, 14, 10), skin, scene)
    bit.visible = false
    return { bit, speed: new THREE.Vector3(), size: 0 }
  })
  const burst = () => bits.forEach(({ bit, speed }, i) => {
    bit.visible = true
    bit.position.copy(AT.enemy).add(new THREE.Vector3((Math.random() - 0.5) * 1.6, 0.9 + Math.random() * 1.5, (Math.random() - 0.5) * 0.6))
    speed.set((Math.random() - 0.5) * 6, 2 + Math.random() * 5, (Math.random() - 0.3) * 6)
    bits[i].size = 0.08 + Math.random() * 0.2
  })

  // --- motion ----------------------------------------------------------------
  const motion = {
    ball: new Spring(heightOf(100), heightOf(100), 320, 24),
    fluid: new Spring(1, 1, 120, 11),
    turn: new Spring(0, 0, 90, 11),
    hop: new Spring(0, 0, 260, 14),
    fall: new Spring(0, 0, 75, 9),
    squash: new Spring(0, 0, 300, 11),
    size: new Spring(1, 1, 190, 14),
    awake: new Spring(1, 1, 60, 14),
    bases: { health: new Spring(0, 0, 260, 13), is_dead: new Spring(0, 0, 260, 13), bar: new Spring(0, 0, 260, 13), enemy: new Spring(0, 0, 260, 13) },
  }
  const bump = (part: Part) => { motion.bases[part].speed = 1.5 }

  // --- the graph itself ------------------------------------------------------
  const report: Report = { health: 100, dead: false, freed: false, runs: { health: 0, is_dead: 0, bar: 0, enemy: 0 } }
  const tell = () => onReport({ ...report, runs: { ...report.runs } })
  const { read, ref, computed, effect, write: assign, stop } = createModel()
  let started = false
  const health = ref('health', 100)
  const isDead = computed('is_dead', () => {
    const dead = read(health) <= 0
    report.runs.is_dead++
    if (started) send('is_dead', () => { motion.hop.speed = 2.6; bump('is_dead') })
    return dead
  })
  effect('$Bar', () => {
    const value = read(health)
    report.runs.bar++
    if (started) send('bar', () => { motion.fluid.target = value / 100; bump('bar') })
  })
  const enter = () => effect('$Enemy', () => {
    const dead = read(isDead)
    report.runs.enemy++
    if (!started || dead === report.dead) return
    after(TRAVEL, () => { motion.turn.target = dead ? Math.PI : 0 })
    after(TRAVEL * 1.6, () => send('enemy', () => { motion.fall.target = dead ? 1 : 0; bump('enemy') }))
    report.dead = dead
  })
  let enemyEffect = enter()
  started = true
  tell()

  const write = (value: number) => {
    const next = Math.round(Math.max(0, Math.min(100, value)))
    if (next === report.health) return
    report.health = next
    report.runs.health++
    motion.ball.target = heightOf(next)
    assign(health, next)
    tell()
  }
  const hit = (damage: number) => {
    if (report.freed) return
    motion.squash.speed = 9
    hurt = 1
    write(report.health - damage)
  }
  const free = () => {
    if (report.freed) return
    stop(enemyEffect) // What the addon does when the owner is freed.
    report.freed = true
    motion.size.target = 0
    burst()
    tubes.enemy.length.target = 0
    // Nothing reads is_dead any more, so it let go of its input too.
    after(0.35, () => { tubes.is_dead.length.target = 0; motion.awake.target = 0 })
    tell()
  }
  const add = () => {
    if (!report.freed) return
    report.freed = false
    motion.fall.now = motion.fall.target = report.health <= 0 ? 1 : 0
    report.dead = report.health <= 0
    motion.turn.target = report.dead ? Math.PI : 0
    enemyEffect = enter()
    motion.size.target = 1
    tubes.is_dead.length.target = tubes.enemy.length.target = 1
    motion.awake.target = 1
    tell()
  }

  // --- pointer ---------------------------------------------------------------
  const pointer = new THREE.Vector2(0, 0)
  const look = new THREE.Vector2(0, 0)
  const ray = new THREE.Raycaster()
  const aim = (event: PointerEvent) => {
    const box = canvas.getBoundingClientRect()
    return new THREE.Vector2(((event.clientX - box.left) / box.width) * 2 - 1, 1 - ((event.clientY - box.top) / box.height) * 2)
  }
  const onMove = (event: PointerEvent) => pointer.copy(aim(event))
  const overEnemy = (event: PointerEvent) => {
    ray.setFromCamera(aim(event), camera)
    return !report.freed && ray.intersectObject(head, true).length > 0
  }
  const onDown = (event: PointerEvent) => { if (overEnemy(event)) { if (report.dead) write(100); else hit(25) } }
  const onHover = (event: PointerEvent) => { canvas.style.cursor = overEnemy(event) ? 'pointer' : '' }
  window.addEventListener('pointermove', onMove, { passive: true })
  canvas.addEventListener('pointerdown', onDown)
  canvas.addEventListener('pointermove', onHover, { passive: true })

  /** The health that puts the ball under a point of the page. */
  const healthAt = (clientY: number) => {
    const box = canvas.getBoundingClientRect()
    const top = project(new THREE.Vector3(AT.health.x, HIGH, AT.health.z))[1]
    const bottom = project(new THREE.Vector3(AT.health.x, LOW, AT.health.z))[1]
    return ((bottom - (clientY - box.top)) / (bottom - top)) * 100
  }

  // --- camera ----------------------------------------------------------------
  let [wide, high] = [1, 1]
  let story = 0
  let shown = 0
  const project = (point: THREE.Vector3): [number, number] => {
    const p = point.clone().project(camera)
    return [((p.x + 1) / 2) * wide, ((1 - p.y) / 2) * high]
  }
  // Finds the closest camera for each view whose picture stays inside the frame.
  interface Shot { eye: THREE.Vector3; target: THREE.Vector3; shift: [number, number] }
  let shots: Shot[] = []
  const compose = ({ around, above, show }: (typeof VIEWS)[number]): Shot => {
    const [left, top, right, bottom] = frame()
    const points = show.flatMap((part) => {
      const [half, tall] = ROOM[part]
      return [-1, 1].flatMap((x) => [-1, 1].flatMap((z) => [0, tall].map((y) => AT[part].clone().add(new THREE.Vector3(x * half, y, z * half)))))
    })
    const target = new THREE.Box3().setFromPoints(points).getCenter(new THREE.Vector3())
    const direction = new THREE.Vector3().setFromSphericalCoords(1, ((90 - above) * Math.PI) / 180, (around * Math.PI) / 180)
    let distance = 30
    let shift: [number, number] = [0, 0]
    camera.clearViewOffset()
    for (let i = 0; i < 6; i++) {
      camera.position.copy(target).addScaledVector(direction, distance)
      camera.lookAt(target)
      camera.updateMatrixWorld()
      camera.updateProjectionMatrix()
      const seen = points.map(project)
      const [x0, x1] = [Math.min(...seen.map((p) => p[0])), Math.max(...seen.map((p) => p[0]))]
      const [y0, y1] = [Math.min(...seen.map((p) => p[1])), Math.max(...seen.map((p) => p[1]))]
      shift = [(x0 + x1 - left - right) / 2, (y0 + y1 - top - bottom) / 2]
      distance *= Math.max((x1 - x0) / (right - left), (y1 - y0) / (bottom - top))
    }
    return { eye: camera.position.clone(), target, shift }
  }
  const resize = () => {
    wide = canvas.clientWidth || 1
    high = canvas.clientHeight || 1
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2))
    renderer.setSize(wide, high, false)
    camera.aspect = wide / high
    shots = VIEWS.map(compose)
  }
  const observer = new ResizeObserver(resize)
  observer.observe(canvas)
  resize()
  const ease = (t: number) => t * t * (3 - 2 * t)
  const eyePoint = new THREE.Vector3()
  const lookPoint = new THREE.Vector3()
  const frameCamera = () => {
    const index = Math.max(0, Math.min(Math.floor(shown), shots.length - 1))
    const [from, to] = [shots[index], shots[Math.min(index + 1, shots.length - 1)]]
    const t = ease(Math.max(0, Math.min(1, shown - index)))
    eyePoint.lerpVectors(from.eye, to.eye, t)
    lookPoint.lerpVectors(from.target, to.target, t)
    if (!still) eyePoint.add(new THREE.Vector3(look.x * 0.6, look.y * 0.35, 0))
    camera.position.copy(eyePoint)
    camera.lookAt(lookPoint)
    camera.setViewOffset(wide, high, THREE.MathUtils.lerp(from.shift[0], to.shift[0], t), THREE.MathUtils.lerp(from.shift[1], to.shift[1], t), wide, high)
    camera.updateMatrixWorld()
  }

  // --- the loop --------------------------------------------------------------
  let hurt = 0
  const scratch = new THREE.Color()
  let eyeColor = new THREE.Color(ACID)
  const sleepy = new THREE.Color(0x7f8f86)
  const step = (delta: number) => {
    clock += delta
    for (let i = later.length - 1; i >= 0; i--) if (later[i].at <= clock) later.splice(i, 1)[0].run()

    ball.position.y = motion.ball.step(delta)
    const level = Math.max(0.0001, motion.fluid.step(delta))
    fluid.scale.y = level * (TUBE + 0.1)
    fluid.visible = cap.visible = level > 0.004
    cap.position.y = 0.6 + fluid.scale.y

    cube.rotation.x = motion.turn.step(delta)
    const awake = motion.awake.step(delta)
    cube.position.y = 1.08 + Math.max(-0.1, motion.hop.step(delta)) * 1.3 - (1 - awake) * 0.18 + Math.abs(Math.sin(cube.rotation.x)) * 0.35
    falseFace.color.setHex(eyeColor.getHex()).lerp(sleepy, 1 - awake)
    trueFace.color.setHex(CORAL).lerp(sleepy, 1 - awake)

    for (const [part, group] of [['health', healthBase], ['is_dead', deadBase], ['bar', barBase], ['enemy', enemyBase]] as const) {
      const push = motion.bases[part].step(delta)
      group.scale.set(1 + push * 0.9, 1 - push * 2, 1 + push * 0.9)
    }

    const calm = still ? 0 : 1
    look.lerp(pointer, 1 - Math.exp(-6 * delta))
    const fallen = motion.fall.step(delta)
    const squash = motion.squash.step(delta)
    hurt = Math.max(0, hurt - delta * 2.4)
    enemy.rotation.x = -1.42 * fallen
    enemy.position.y = 0.3 + 0.36 * Math.max(0, fallen)
    enemy.scale.setScalar(Math.max(0.0001, motion.size.step(delta)))
    head.rotation.y = (1 - fallen) * (look.x - 0.35) * 0.62
    head.rotation.x = (1 - fallen) * -look.y * 0.26
    head.rotation.z = squash * 0.16 * Math.sin(clock * 30)
    const breath = Math.sin(clock * 2.1) * 0.012 * calm * (1 - fallen)
    head.scale.set(1 + squash * 0.35 - breath, 1 - squash * 0.4 + breath, 1 + squash * 0.35)
    head.position.y = 1.42 * head.scale.y
    const blink = calm && clock % 4.6 < 0.13 ? 0.08 : 1
    const open = fallen > 0.35 ? 0.1 : blink
    eyes.forEach((eye) => { eye.scale.y += (open - eye.scale.y) * Math.min(1, delta * 26) })
    eyeSkin.color.copy(scratch.copy(eyeColor).lerp(coral.color, hurt))

    for (const { curve, line, count, length } of Object.values(tubes)) {
      void curve
      const part = Math.max(0, Math.min(1, length.step(delta)))
      line.geometry.setDrawRange(0, Math.floor((count / 3) * part) * 3)
      line.visible = part > 0.01
    }
    for (const pulse of pulses) {
      if (!pulse.drop.visible) continue
      pulse.time += delta / TRAVEL
      if (pulse.time >= 1) pulse.drop.visible = false
      else {
        tubes[pulse.wire].curve.getPoint(pulse.time, pulse.drop.position)
        pulse.drop.scale.setScalar(0.7 + Math.sin(pulse.time * Math.PI) * 0.5)
      }
    }
    for (const item of bits) {
      if (!item.bit.visible) continue
      item.speed.y -= 15 * delta
      item.bit.position.addScaledVector(item.speed, delta)
      if (item.bit.position.y < item.size && item.speed.y < 0) {
        item.bit.position.y = item.size
        item.speed.multiplyScalar(0.55).y *= -0.7
      }
      item.size = Math.max(0, item.size - delta * 0.11)
      item.bit.scale.setScalar(item.size)
      if (item.size <= 0.004) item.bit.visible = false
    }
    shown += (story - shown) * (still ? 1 : 1 - Math.exp(-7 * delta))
    frameCamera()
  }

  const labelAt = (part: Part, forward: number, up = 0) => project(AT[part].clone().add(new THREE.Vector3(0, up, forward)))
  const draw = () => {
    renderer.render(scene, camera)
    onPlace({
      health: labelAt('health', 1.05),
      is_dead: labelAt('is_dead', 1.15),
      bar: labelAt('bar', 0, 3.75),
      enemy: labelAt('enemy', 1.75),
      ball: project(ball.getWorldPosition(new THREE.Vector3())),
    })
  }

  /** Puts everything in place, without the camera's flight there. */
  const settle = () => {
    shown = story
    step(1 / 240)
  }

  let handle = 0
  let last = 0
  const loop = (time: number) => {
    handle = requestAnimationFrame(loop)
    // Small steps keep the springs stable when frames are slow.
    let delta = Math.min(0.1, (time - last) / 1000)
    last = time
    while (delta > 0) {
      step(Math.min(delta, 1 / 90))
      delta -= 1 / 90
    }
    draw()
  }
  const run = (on: boolean) => {
    cancelAnimationFrame(handle)
    if (on) {
      settle()
      last = performance.now()
      handle = requestAnimationFrame(loop)
    }
  }

  let prepared: Promise<unknown> = Promise.resolve()
  return {
    /** Has the browser compile the shaders without holding up the page. */
    prepare: () => (prepared = renderer.compileAsync(scene, camera)),
    write,
    hit,
    free,
    add,
    healthAt,
    run,
    /** How far the reader is, from 0 (the start) to 4 (the last view). */
    tellStory: (progress: number) => { story = Math.max(0, Math.min(VIEWS.length - 1, progress)) },
    /** Ink on acid by day, acid on ink by night. */
    paint: (dark: boolean) => {
      eyeColor = new THREE.Color(dark ? INK : ACID)
      skin.color.setHex(dark ? ACID : INK)
      wire.color.setHex(dark ? 0x9fb53a : INK)
      base.color.setHex(dark ? 0x23443d : 0xeef4cf)
      shade.color.setHex(dark ? 0x000000 : INK)
      shade.opacity = dark ? 0.5 : 0.24
      scene.environmentIntensity = dark ? 0.6 : 1
    },
    dispose: () => {
      run(false)
      observer.disconnect()
      window.removeEventListener('pointermove', onMove)
      canvas.removeEventListener('pointerdown', onDown)
      canvas.removeEventListener('pointermove', onHover)
      // three.js throws if its renderer goes while shaders are still compiling.
      prepared.finally(() => {
        scene.traverse((object) => { if (object instanceof THREE.Mesh) object.geometry.dispose() })
        environment.dispose()
        renderer.dispose()
      })
    },
  }
}
