<script setup lang="ts">
// What the reader can do to a picture, and the sentence that says what it did.
// Nothing moves when its words change.
export interface Action { label: string; run: () => void; off?: boolean }
defineProps<{ sentence: string; actions: Action[]; label: string }>()
const parts = (text: string) => text.split('`')
</script>

<template>
  <div role="group" :aria-label="label">
    <p class="sentence" role="status"><template v-for="(part, i) in parts(sentence)" :key="i"><code v-if="i % 2">{{ part }}</code><template v-else>{{ part }}</template></template></p>
    <div class="buttons">
      <button v-for="(action, i) in actions" :key="i" type="button" :class="i ? 'link' : 'button'" :aria-disabled="action.off" @click="action.off || action.run()">{{ action.label }}</button>
    </div>
  </div>
</template>

<style scoped>
.sentence { min-height: 26px; }
.sentence code { font: 600 14px var(--vp-font-family-mono); font-stretch: 80%; }
.buttons { display: flex; align-items: center; gap: 24px; margin-top: 16px; }
.button { flex: none; min-width: 164px; height: 48px; padding: 0 24px; border-radius: 24px; background: var(--print); color: var(--ground); font: inherit; font-weight: 700; white-space: nowrap; }
.button[aria-disabled='true'] { background: none; box-shadow: inset 0 0 0 2.5px var(--quiet); color: var(--quiet); cursor: default; }
.link { white-space: nowrap; padding: 8px 0; margin: -8px 0; font: inherit; font-weight: 700; text-decoration: underline; text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.link[aria-disabled='true'] { color: var(--quiet); text-decoration: none; cursor: default; }
/* Beside the code and on a phone, a sentence takes two lines. In between, it has the whole width. */
@media (max-width: 639px), (min-width: 1000px) and (max-width: 1199px) { .sentence { min-height: 52px; text-wrap: balance; } }
/* On the smallest phones, the last one may go to a line of its own. */
@media (max-width: 389px) { .buttons { flex-wrap: wrap; gap: 12px 16px; } .button { min-width: 120px; } }
</style>
