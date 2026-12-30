<script setup lang="ts">
// The buttons that take a change through a script, one step at a time, and the
// sentence that says what the step did. Nothing here moves when its words change.
import type { useSteps } from './steps'

const { steps } = defineProps<{ steps: ReturnType<typeof useSteps>; trigger: string; again: string; sentence: string }>()
const arrows = (event: KeyboardEvent) => {
  const go = { ArrowRight: steps.next, ArrowLeft: steps.back }[event.key]
  if (!go) return
  event.preventDefault()
  go()
}
/** The names from the code are set like code. */
const parts = (text: string) => text.split('`')
</script>

<template>
  <div class="stepper" role="group" aria-label="Step through the change" @keydown="arrows">
    <p class="sentence" role="status"><template v-for="(part, i) in parts(sentence)" :key="i"><code v-if="i % 2">{{ part }}</code><template v-else>{{ part }}</template></template></p>
    <div class="buttons">
      <button type="button" class="button" @click="steps.next">{{ !steps.isDone ? 'Next step' : steps.isOver ? again : trigger }}</button>
      <button type="button" class="link" :aria-disabled="steps.isAtStart" @click="steps.back">Back</button>
      <button type="button" class="link" :aria-disabled="steps.isOver" @click="steps.isOver || steps.play()">{{ steps.isPlaying ? 'Stop' : 'Play' }}</button>
      <span class="count">{{ steps.isAtStart ? '' : `${steps.at.step} of ${steps.count}` }}</span>
    </div>
  </div>
</template>

<style scoped>
.sentence { height: 52px; text-wrap: balance; }
.sentence code { font: 600 14px var(--vp-font-family-mono); font-stretch: 80%; }
.buttons { display: flex; align-items: center; gap: 24px; margin-top: 16px; }
.button { flex: 0 1 164px; white-space: nowrap; height: 48px; border-radius: 24px; background: var(--print); color: var(--ground); font: inherit; font-weight: 700; }
.link { padding: 8px 0; margin: -8px 0; font: inherit; font-weight: 700; text-align: left; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.link[aria-disabled='true'] { color: var(--quiet); text-decoration: none; cursor: default; }
.link:last-of-type { width: 36px; }
.count { min-width: 42px; margin-left: auto; text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
@media (max-width: 999px) { .sentence { height: 78px; } }
@media (max-width: 607px) { .buttons { gap: 20px; } }
</style>
