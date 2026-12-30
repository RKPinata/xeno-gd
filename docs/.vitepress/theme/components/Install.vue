<script setup lang="ts">
// How to get xeno: a sentence to hand to a coding agent, or the two steps that it
// would take. Both have the same shape, so nothing moves from one to the other.
import { onBeforeUnmount, ref, useId } from 'vue'

const REPO = 'https://github.com/RKPinata/xeno-gd'
const PROMPT = `Install xeno in this Godot project from ${REPO}, following its skills/xeno/SKILL.md.`
const TABS = ['Agent', 'By hand']
const open = ref(0)
const id = useId()

const line = ref<HTMLElement>()
const state = ref<'' | 'copied' | 'marked'>('')
let timer: ReturnType<typeof setTimeout> | undefined
const copy = async () => {
  try {
    await navigator.clipboard.writeText(PROMPT)
    state.value = 'copied'
  } catch {
    // Where the page may not copy, it selects the text, and the reader copies it.
    getSelection()!.selectAllChildren(line.value!)
    state.value = 'marked'
  }
  clearTimeout(timer)
  timer = setTimeout(() => { state.value = '' }, 5000)
}
onBeforeUnmount(() => clearTimeout(timer))

const tabs = ref<HTMLElement[]>([])
const move = (event: KeyboardEvent) => {
  if (!['ArrowLeft', 'ArrowRight'].includes(event.key)) return
  event.preventDefault()
  open.value = 1 - open.value
  tabs.value[open.value].focus()
}
</script>

<template>
  <div class="install">
    <div class="tabs" role="tablist" aria-label="How to install xeno" @keydown="move">
      <button v-for="(tab, i) in TABS" :id="`${id}-tab-${i}`" :key="tab" ref="tabs" type="button" role="tab" :aria-selected="open === i" :aria-controls="`${id}-${i}`" :tabindex="open === i ? 0 : -1" @click="open = i">{{ tab }}</button>
    </div>
    <div class="ways">
      <div :id="`${id}-0`" role="tabpanel" :aria-labelledby="`${id}-tab-0`" :class="{ shut: open !== 0 }">
        <p class="line"><span ref="line" :class="{ copied: state === 'copied' }">{{ PROMPT }}</span></p>
        <p class="links">
          <button type="button" class="button" @click="copy">{{ state === 'copied' ? 'Copied' : state ? 'Press Ctrl+C' : 'Copy for your agent' }}</button>
          <!-- What to do with it, for as long as it matters, in the place of the link. -->
          <span class="next" role="status"><template v-if="state === 'copied'">Paste it into <span class="wide">Claude Code, Cursor or any other agent</span><span class="narrow">your coding agent</span>.</template></span>
          <span v-show="state !== 'copied'"><slot /></span>
        </p>
      </div>
      <div :id="`${id}-1`" role="tabpanel" :aria-labelledby="`${id}-tab-1`" :class="{ shut: open !== 1 }">
        <ol class="line">
          <li>Download the repository.</li>
          <li>Copy <b>addons/xeno</b> into your project's <b>addons</b> folder.</li>
          <li class="plain">There is no plugin to enable.</li>
        </ol>
        <p class="links">
          <a class="button" :href="`${REPO}/archive/refs/heads/main.zip`">Download</a>
          <slot />
        </p>
      </div>
    </div>
  </div>
</template>

<style scoped>
.tabs { display: flex; gap: 24px; }
.tabs button { font: inherit; font-weight: 700; padding: 8px 0; margin: -8px 0; }
.tabs [aria-selected='true'] { text-decoration: underline; text-decoration-color: var(--x-signal); text-decoration-thickness: 2.5px; text-underline-offset: 5px; }
.ways { display: grid; margin-top: 12px; }
.ways > * { grid-area: 1 / 1; min-width: 0; display: flex; flex-direction: column; justify-content: space-between; }
.shut { visibility: hidden; }
.line { max-width: 500px; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; overflow-wrap: anywhere; }
.line b { font-weight: 800; }
/* What has just been copied is marked like everything else that has just changed. */
.copied { background: var(--x-signal); color: var(--x-ink); padding: 3px 0; box-shadow: 5px 0 var(--x-signal), -5px 0 var(--x-signal); -webkit-box-decoration-break: clone; box-decoration-break: clone; }
.line li { padding-left: 28px; position: relative; counter-increment: step; }
.line li::before { content: counter(step); position: absolute; left: 0; font-weight: 800; }
.line .plain::before { content: none; }
.next { line-height: 24px; }
.next:empty, .narrow { display: none; }
.links { display: flex; align-items: center; gap: 24px; margin-top: 20px; }
.button { min-width: 212px; height: 48px; padding: 0 24px; border-radius: 24px; background: var(--print); color: var(--ground); font: inherit; font-weight: 700; line-height: 48px; text-align: center; }
@media (max-width: 607px) {
  .wide, .plain { display: none; }
  .narrow { display: inline; }
  .links { gap: 18px; } .button { min-width: 188px; padding: 0 12px; } }
</style>
