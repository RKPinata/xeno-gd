<script setup lang="ts">
// How to get xeno, set as a file in an editor: a sentence to hand to a coding agent,
// or the two steps that it would take. Both have the same shape, so nothing moves
// from one to the other.
import { onBeforeUnmount, ref, useId } from 'vue'

const REPO = 'https://github.com/RKPinata/xeno-gd'
const PROMPT = `Install xeno in this Godot project from ${REPO}, following its skills/xeno/SKILL.md.`
const TABS = ['Coding agent', 'By hand']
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
    <div class="editor">
      <div class="bar">
        <div class="tabs" role="tablist" aria-label="How to install xeno" @keydown="move">
          <button v-for="(tab, i) in TABS" :id="`${id}-tab-${i}`" :key="tab" ref="tabs" type="button" role="tab" :aria-selected="open === i" :aria-controls="`${id}-${i}`" :tabindex="open === i ? 0 : -1" @click="open = i">{{ tab }}</button>
        </div>
        <button v-if="open === 0" type="button" class="action" @click="copy">
          <svg viewBox="0 0 20 20" aria-hidden="true"><path v-if="state === 'copied'" d="M3.500 10.500l4.500 4.500 8.500-10" /><path v-else d="M7 7h9.500v9.500H7zM13 7V3.500H3.500V13H7" /></svg>
          {{ state === 'copied' ? 'Copied' : state ? 'Now copy it' : 'Copy' }}
        </button>
        <a v-else class="action" :href="`${REPO}/releases/latest/download/xeno.zip`">
          <svg viewBox="0 0 20 20" aria-hidden="true"><path d="M10 3v10M5.500 9L10 13.500 14.500 9M3.500 17h13" /></svg>
          Download
        </a>
        <span class="said" role="status">{{ state === 'copied' ? 'Copied. Paste it into your coding agent.' : state ? 'Your browser blocked the copy. The text is selected, so you can copy it yourself.' : '' }}</span>
      </div>
      <div class="ways">
        <ol :id="`${id}-0`" role="tabpanel" :aria-labelledby="`${id}-tab-0`" :class="{ shut: open !== 0 }">
          <li><i># Paste this into your coding agent</i></li>
          <li><span ref="line" :class="{ copied: state === 'copied' }">{{ PROMPT }}</span></li>
        </ol>
        <ol :id="`${id}-1`" role="tabpanel" :aria-labelledby="`${id}-tab-1`" :class="{ shut: open !== 1 }">
          <li>Download <b>xeno.zip</b>.</li>
          <li>Unzip it into your project folder, so that you have <b>addons/xeno</b>. There is nothing to enable.</li>
        </ol>
      </div>
    </div>
    <p class="links"><slot /></p>
  </div>
</template>

<style scoped>
/* An editor is dark, whichever way around the page is printed. */
.editor { max-width: 500px; border-radius: 16px; background: var(--x-ink); color: #eef4e2; overflow: hidden; }
.dark .editor { background: #07110f; }
.bar { display: flex; align-items: center; justify-content: space-between; padding: 0 8px 0 18px; border-bottom: 1px solid #3a5850; }
.tabs { display: flex; gap: 20px; }
.tabs button { height: 44px; white-space: nowrap; font: inherit; font-size: 15px; font-weight: 700; color: #a9bbb0; border-bottom: 2.5px solid transparent; }
.tabs [aria-selected='true'] { color: inherit; border-color: var(--x-signal); }
.action { display: flex; align-items: center; gap: 8px; height: 44px; padding: 0 10px; font: inherit; font-size: 15px; font-weight: 700; color: var(--x-acid); }
.home .editor .action { text-decoration: none; }
.action:hover { color: #fff; }
.action svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; }
.editor :is(a, button):focus-visible { outline: 2.5px solid var(--x-acid) !important; outline-offset: -5px !important; }
.said { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
.ways { display: grid; padding: 12px 18px 14px 0; }
.ways > * { grid-area: 1 / 1; min-width: 0; }
.shut { visibility: hidden; }
ol { margin: 0; padding: 0; list-style: none; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; overflow-wrap: anywhere; }
li { position: relative; padding-left: 44px; counter-increment: line; }
li::before { content: counter(line); position: absolute; left: 0; width: 28px; text-align: right; color: #7d9389; }
i { font-style: normal; color: #a9bbb0; }
b { font-weight: 800; color: var(--x-acid); }
/* What has just been copied is marked like everything else that has just changed. */
.copied { background: var(--x-signal); color: var(--x-ink); padding: 3px 0; box-shadow: 5px 0 var(--x-signal), -5px 0 var(--x-signal); -webkit-box-decoration-break: clone; box-decoration-break: clone; }
.links { margin-top: 18px; }
/* The address stays in one piece. */
@media (max-width: 607px) { ol { font-size: 12.5px; line-height: 21px; } li { padding-left: 36px; } li::before { width: 22px; } .ways { padding-right: 10px; } }
@media (max-width: 359px) { .bar { padding: 0 4px 0 14px; } .tabs { gap: 14px; } .tabs button, .action { font-size: 14px; } }
</style>
