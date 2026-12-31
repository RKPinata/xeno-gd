<script setup lang="ts">
// The enemy has been hit all the way down the page. It has learned.
import { computed, onBeforeUnmount, ref } from 'vue'
import { useGlide } from './glide'
import Specimen, { type Figure } from './Specimen.vue'

const misses = ref(0)
/** How much of it is behind the edge: 0 looks over it, 1 is gone. */
const hidden = ref(0)
const { now } = useGlide(() => [hidden.value * 100], 14)
const isDown = computed(() => hidden.value === 1)

let timers: ReturnType<typeof setTimeout>[] = []
const hit = () => {
  timers.forEach(clearTimeout)
  misses.value++
  hidden.value = 1
  timers = [setTimeout(() => { hidden.value = 0.45 }, 1100), setTimeout(() => { hidden.value = 0 }, 2300)]
}
onBeforeUnmount(() => timers.forEach(clearTimeout))

const cast = (width: number, height: number): Figure[] => {
  const size = Math.min(width * 0.86, height * 1.72)
  return [{ x: width / 2, y: height + size * (-0.04 + (now.value[0] / 100) * 0.56), size, turn: -0.32, shut: isDown.value }]
}
defineExpose({ hit, misses })
</script>

<template>
  <Specimen :cast="cast" :curious="0.4" blinks label="The enemy looks over the edge of the page">
    <button type="button" class="touch" tabindex="-1" aria-label="Hit the enemy" @click="hit" />
  </Specimen>
</template>

<style scoped>
/* It hides behind the bottom edge, so nothing of it shows below that. */
.specimen { clip-path: inset(-48px -48px 0); }
.touch { position: absolute; inset: 0; }
</style>
