// Numbers that follow others: where something is, while it is on its way to where
// it belongs. Specimen.vue puts a creature where it is told, so what moves across
// the page is moved here.

import { onBeforeUnmount, onMounted, ref, watch } from 'vue'

export function useGlide(targets: () => number[], rate = 11) {
  const now = ref(targets())
  let still = true
  let handle = 0
  let last = 0
  const loop = (time: number) => {
    const share = 1 - Math.exp((-rate * Math.min(50, time - last)) / 1000)
    last = time
    const to = targets()
    const isThere = to.every((one, i) => Math.abs(one - now.value[i]) < 0.3)
    now.value = isThere ? to : to.map((one, i) => now.value[i] + (one - now.value[i]) * share)
    handle = isThere ? 0 : requestAnimationFrame(loop)
  }
  onMounted(() => { still = matchMedia('(prefers-reduced-motion: reduce)').matches })
  onBeforeUnmount(() => cancelAnimationFrame(handle))
  watch(targets, (to, from) => {
    if (still) { now.value = to; return }
    if (handle || to.every((one, i) => one === from[i])) return
    last = performance.now()
    handle = requestAnimationFrame(loop)
  })
  return {
    now,
    /** Puts some of them where they belong at once. */
    jump: (...indexes: number[]) => { const to = targets(); now.value = now.value.map((one, i) => (indexes.includes(i) ? to[i] : one)) },
  }
}
