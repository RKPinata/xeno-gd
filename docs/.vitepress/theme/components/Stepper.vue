<script setup lang="ts">
// The buttons that take a change through a script, one step at a time, and the
// sentence that says what the step did. Nothing here moves when its words change.
import { computed, nextTick, ref } from 'vue'
import type { useSteps } from './steps'

const { steps, trigger, again } = defineProps<{ steps: ReturnType<typeof useSteps>; trigger: string; again: string; sentence: string }>()
const arrows = (event: KeyboardEvent) => {
  const go = { ArrowRight: steps.next, ArrowLeft: steps.back }[event.key]
  if (!go) return
  event.preventDefault()
  go()
}
const label = computed(() => steps.isPlaying ? 'Pause' : steps.isAtStart ? 'Step through' : !steps.isDone ? 'Next step' : steps.isOver ? again : trigger)
const main = ref<HTMLButtonElement>()
const watch = async () => {
  steps.play()
  // The button that was pressed is gone, and this one took over.
  await nextTick()
  main.value?.focus({ preventScroll: true })
}
/** The names from the code are set like code. */
const parts = (text: string) => text.split('`')
</script>

<template>
  <div class="stepper" role="group" aria-label="Step through one hit" @keydown="arrows">
    <p class="sentence" role="status" :aria-live="steps.isPlaying ? 'off' : 'polite'"><template v-for="(part, i) in parts(sentence)" :key="i"><code v-if="i % 2">{{ part }}</code><template v-else>{{ part }}</template></template></p>
    <!-- The reader steps or watches: once one is chosen, only its own buttons are there. -->
    <div class="buttons">
      <button ref="main" type="button" class="button" @click="steps.isPlaying ? steps.play() : steps.next()">{{ label }}</button>
      <button v-if="steps.isAtStart" type="button" class="button other" @click="watch">Play</button>
      <button v-else-if="!steps.isPlaying" type="button" class="link" @click="steps.back">Back</button>
      <span class="count">{{ steps.isAtStart ? '' : `${steps.at.step} of ${steps.count}` }}</span>
    </div>
  </div>
</template>

<style scoped>
.sentence { min-height: 52px; text-wrap: balance; }
.sentence code { font: 600 14px var(--vp-font-family-mono); font-stretch: 80%; }
.buttons { display: flex; align-items: center; gap: 24px; margin-top: 16px; }
.button { flex: 0 1 164px; white-space: nowrap; height: 48px; border-radius: 24px; background: var(--print); color: var(--ground); font: inherit; font-weight: 700; }
.other { flex-basis: 112px; border: 2.5px solid var(--print); background: none; color: var(--print); margin-left: -8px; }
.link { padding: 8px 0; margin: -8px 0; font: inherit; font-weight: 700; text-align: left; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.count { min-width: 42px; margin-left: auto; text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
/* Below this width a sentence takes three lines, also beside the code. */
@media (max-width: 1199px) { .sentence { min-height: 78px; } }
@media (max-width: 607px) { .buttons { gap: 20px; } }
</style>
