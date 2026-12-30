<script setup lang="ts">
// A few lines of GDScript, set straight on the page. A line that the graph runs
// has a tape beside it: one column for every write, with a tall mark where the
// line did something, a short one where it ran for nothing, a dot where it slept.
//
// Where the graph is stepped through instead, a line that takes part is marked the
// way its part of the picture is, and pointing at one points at the other.
import type { Entry } from './live'
import type { Mark } from './steps'

export interface Line {
  code: string
  /** What stands in for the @ in the code: a value that is live. */
  value?: string | number
  /** Which part of the graph this line is. */
  name?: string
  /** Whether it is inside a function. Its mark goes into the room that the tab leaves. */
  inside?: boolean
}
defineProps<{ lines: Line[]; log?: Entry[]; touched?: boolean; legend?: string; marks?: Record<string, Mark> }>()
const pointed = defineModel<string>('pointed')

const TOKENS = /(#[^@]*)|\b(extends|var|func|return|not)\b|(\bX\b)|(@)/g
const paint = ({ code, value }: Line, live = false) => code.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
  .replace(TOKENS, (all, comment, keyword, x) => comment ? `<i>${all}</i>` : keyword || x ? `<b>${all}</b>` : `<mark class="${live ? 'just' : ''}">${value}</mark>`)
const mark = (entry: Entry, name: string) => (entry.changed.includes(name) ? 'did' : entry.ran.includes(name) ? 'ran' : 'slept')
</script>

<template>
  <div class="gd">
    <div v-for="(line, index) in lines" :key="index" class="line" :class="{ empty: !line.code }">
      <template v-if="marks && line.name">
        <i v-if="marks[line.name]" class="dot" :class="{ same: !marks[line.name].changed }" />
        <!-- The tab is real, so that the script can be copied. -->
        <code>{{ line.inside ? '\t' : '' }}<span tabindex="0" class="mark" :class="{ now: marks[line.name]?.now, changed: marks[line.name]?.changed, same: marks[line.name]?.changed === false, pointed: pointed === line.name }"
          @pointerenter="pointed = line.name" @pointerleave="pointed = undefined" @focus="pointed = line.name" @blur="pointed = undefined" v-html="paint(line)" /></code>
      </template>
      <code v-else v-html="paint(line, touched)" />
      <span v-if="line.name && log" class="tape" aria-hidden="true"><i v-for="entry in log" :key="entry.id" :class="[mark(entry, line.name), { new: entry.isNew }]" /></span>
      <span v-else-if="index === 0 && legend && log?.length" class="key">{{ legend }}</span>
    </div>
  </div>
</template>

<style scoped>
.gd { font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; }
.line { position: relative; display: flex; flex-wrap: wrap; justify-content: space-between; column-gap: 24px; }
code { white-space: pre-wrap; tab-size: 28px; font: inherit; min-height: 24px; }
.empty { height: 12px; }
.empty code { min-height: 0; }
.line .dot { position: absolute; left: 0; top: 4px; }
code :deep(b) { font-weight: 800; }
code :deep(i) { font-style: normal; color: var(--quiet); }
code :deep(mark) { background: none; color: inherit; font-weight: 800; padding: 2px 5px; margin: 0 -5px; }
code :deep(mark.just) { animation: news 0.9s ease-in; }
/* The newest write is on the right, and it is coral while it is news. */
.tape { display: flex; margin-left: auto; align-items: flex-end; justify-content: flex-end; gap: 5.5px; width: 224px; height: 20px; }
.tape i { width: 2.5px; height: 2.5px; background: currentColor; }
.tape .ran { height: 8px; }
.tape .did { height: 20px; }
.tape .did.new { animation: news 0.9s ease-in; }
.key { color: var(--quiet); }
@keyframes news { 0%, 60% { background: var(--x-signal); color: var(--x-ink); } }
@media (max-width: 999px) { .tape { justify-content: flex-start; margin-left: 0; width: 100%; margin-bottom: 8px; } .tape:empty { display: none; } .key { width: 100%; } }
</style>
