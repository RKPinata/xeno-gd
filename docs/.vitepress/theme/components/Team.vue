<script setup lang="ts">
// One creature for each item of a list, tallest first. Only the one that changed
// turns red. The others may make room, but nothing of theirs runs.
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import Controls from './Controls.vue'
import Gdscript from './Gdscript.vue'
import { useGlide } from './glide'
import { outlineOf, pathOf, TILT, type Place } from './outline'
import Specimen, { type Figure } from './Specimen.vue'
import type { Mark } from './steps'

const TURN = -0.32
const ROOM = 7 // how many there can be
const across = ref(ROOM) // and how many of them beside each other
const rows = computed(() => Math.ceil(ROOM / across.value))
const NAMES = ['Pip', 'Zed', 'Moss', 'Olive', 'Bo', 'Kit', 'Wren', 'Fig', 'Ada', 'Lou', 'Nib', 'Gus']

interface Pet { name: string; level: number; id: number }
let made = 0
const adopt = (level: number): Pet => ({ name: NAMES[made % NAMES.length], level, id: made++ })
const pets = ref([2, 6, 5, 3, 3, 1].map(adopt))
const order = computed(() => [...pets.value].sort((a, b) => b.level - a.level))

// Every creature keeps its place in here for as long as it is there, so that the
// picture knows which is which.
const cells = reactive<(Pet | undefined)[]>([...pets.value, undefined])
const chosen = ref(pets.value[0].id)
const changed = ref<number>()
const leaving = ref<number>()
/** Whether the one that leaves has turned red, and goes now. */
const isGoing = ref(false)

const spot = (id: number) => order.value.findIndex((one) => one.id === id)
// However high its level, it stays inside its own place, and so does the line around it.
const tall = (level: number) => 0.92 - 0.46 * 0.78 ** (level - 1)
// Where each belongs, counted in places, and its height in parts of a place.
const { now, jump } = useGlide(() => cells.flatMap((one) => {
  const at = one ? Math.max(0, spot(one.id)) : 0
  return [at % across.value, Math.floor(at / across.value), one ? tall(one.level) : 0].map((value) => value * 100)
}))
const place = (width: number, height: number, i: number): Place & { floor: number } => {
  const [column, row, high] = now.value.slice(3 * i, 3 * i + 3).map((value) => value / 100)
  const pitch = width / across.value
  const size = Math.max(1, high * pitch)
  const floor = (height * (row + 1)) / rows.value - 58
  return { x: pitch * (column + 0.5), y: floor - (size / 2) * Math.cos(TILT), size, turn: TURN, floor }
}
onMounted(() => {
  const narrow = matchMedia('(max-width: 607px)')
  const set = () => {
    across.value = narrow.matches ? 4 : ROOM
    jump(...now.value.keys()) // another layout, and nothing that happened
  }
  narrow.addEventListener('change', set)
  set()
})
const cast = (width: number, height: number): Figure[] => cells.map((one, i) => {
  const isNew = one !== undefined && (changed.value === one.id || leaving.value === one.id)
  return { ...place(width, height, i), level: isNew ? 0 : 1, was: 1, gone: !one || (isGoing.value && leaving.value === one.id) }
})
const ring = (at: Place) => `${pathOf(outlineOf(at, 6).walk(0, 2 * Math.PI))}Z`

// --- what the reader can do -------------------------------------------------------
const marks = ref<Record<string, Mark>>({})
/** The line of code that is pointed at: it lights up what it made. */
const pointed = ref<string>()
const sentence = ref('Six pets, six nodes. Pick one and level it up.')
const did = { changed: true, now: true }
const others = () => {
  const count = pets.value.length - 1
  return count > 1 ? ` The other ${count} did not change.` : count ? ' The other one did not change.' : ''
}

const levelUp = () => {
  const one = pets.value.find(({ id }) => id === chosen.value)!
  const before = spot(one.id)
  one.level++
  changed.value = one.id
  marks.value = { sort: did }
  sentence.value = `${one.name} is level ${one.level}${spot(one.id) < before ? ', moves up' : ''} and stays selected.${others()}`
}
const add = () => {
  while (pets.value.some(({ name }) => name === NAMES[made % NAMES.length])) made++ // no two of the same name
  const one = adopt(1)
  const i = cells.indexOf(undefined)
  pets.value.push(one)
  cells[i] = pets.value.at(-1)
  jump(3 * i, 3 * i + 1, 3 * i + 2)
  changed.value = one.id
  marks.value = { list: { changed: true, now: false }, make: did, sort: { changed: true, now: false } }
  sentence.value = `One new node, for ${one.name}.${others()}`
}
let timers: ReturnType<typeof setTimeout>[] = []
onBeforeUnmount(() => timers.forEach(clearTimeout))
const remove = () => {
  const i = cells.findIndex((one) => one?.id === chosen.value)
  const one = cells[i]!
  const at = spot(one.id)
  changed.value = undefined
  leaving.value = one.id
  marks.value = { list: did }
  sentence.value = `${one.name} left, and its node is freed.${others()}`
  // It turns red, then it goes, and then the others close the gap.
  const close = () => {
    pets.value = pets.value.filter(({ id }) => id !== one.id)
    cells[i] = undefined
    leaving.value = undefined
    isGoing.value = false
    // Unless the reader has picked another one in the meantime.
    if (chosen.value === one.id) chosen.value = order.value[Math.min(at, order.value.length - 1)].id
  }
  timers = [setTimeout(() => { isGoing.value = true }, 600), setTimeout(close, 1050)]
}
const isBusy = computed(() => leaving.value !== undefined)
</script>

<template>
  <Gdscript v-model:pointed="pointed" class="script" :marks="marks" :lines="[
    { code: '# pets.gd' },
    { code: 'func _ready():' },
    { code: 'X.sync_each(pets, $Pets, build, by_level)', name: 'list', inside: true },
    { code: '' },
    { code: 'func build(pet):' },
    { code: 'var card := Card.instantiate()', name: 'make', inside: true },
    { code: 'card.pet = pet  # syncs its own label', inside: true },
    { code: 'return card', inside: true },
    { code: '' },
    { code: 'func by_level(pet):' },
    { code: 'return -pet.level.value', name: 'sort', inside: true },
  ]" />
  <Specimen class="picture" :cast="cast" label="The pets, highest level first">
    <template #default="{ width, height }">
      <!-- In the order they stand in, which is the order the Tab key takes them in. -->
      <template v-for="one in order" :key="one.id">
        <template v-for="at in [place(width, height, cells.indexOf(one))]" :key="0">
          <svg v-if="chosen === one.id && leaving !== one.id" aria-hidden="true"><path :d="ring(at)" /></svg>
          <button type="button" class="pet" :aria-pressed="chosen === one.id" :style="{ left: `${at.x}px`, top: `${at.floor - at.size}px`, width: `${width / across}px`, height: `${at.size + 58}px` }" @click="chosen = one.id">
            <span class="mark" :class="{ now: changed === one.id || leaving === one.id, changed: true, pointed: pointed === 'list' || pointed === 'make' }"><b>{{ one.name }}</b><br><span :class="{ level: pointed === 'sort' }">{{ leaving === one.id ? 'freed' : `Lv ${one.level}` }}</span></span>
          </button>
        </template>
      </template>
    </template>
  </Specimen>
  <Controls class="controls" label="Change the pets" :sentence="sentence" :actions="[
    { label: 'Level up', run: levelUp, off: isBusy },
    { label: 'Remove', run: remove, off: isBusy || pets.length < 2 },
    { label: 'Add one', run: add, off: isBusy || pets.length === ROOM },
  ]" />
</template>

<style scoped>
/* As high as the tallest one gets, with its name below it. */
.picture { height: min(236px, 72px + 13.2vw); }
svg { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; fill: none; stroke: var(--print); stroke-width: 2.5; pointer-events: none; }
.pet { position: absolute; transform: translateX(-50%); display: flex; align-items: flex-end; justify-content: center; font: 500 14px/20px var(--vp-font-family-mono); font-stretch: 80%; }
.pet b { font-weight: 800; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 3px; }
button.pet.pet:focus-visible { outline: none; }
.pet:focus-visible .mark { outline: 2.5px solid var(--print); outline-offset: 2px; }
.level { outline: 2.5px solid var(--print); outline-offset: -1.5px; padding: 0 5px; margin: 0 -5px; }
.pet .mark { margin: 0; padding: 2px 5px; }
@media (max-width: 607px) { .picture { height: calc(117px + 47.5vw); } } /* two rows */
</style>
