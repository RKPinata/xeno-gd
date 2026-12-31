<script setup lang="ts">
// A few lines of GDScript, set straight on the page. A line that takes part in a
// change is marked the way its part of the picture is, and pointing at one points
// at the other. A line that the editor would not take is underlined, with what it says.
import type { Mark } from './steps'

export interface Line {
  code: string
  /** Which part of the graph this line is. */
  name?: string
  /** How many tabs it is indented by. Its mark goes into the room that they leave. */
  inside?: number
  /** Whether it is not written yet. It keeps its room. */
  later?: boolean
  /** Whether it is in an effect that has stopped. */
  stopped?: boolean
  /** What is wrong with this line, in the words of Godot's editor. */
  error?: string
}
defineProps<{ lines: Line[]; marks?: Record<string, Mark> }>()
const pointed = defineModel<string>('pointed')

// The tabs are real, so that the script can be copied.
const tabs = ({ inside = 0 }: Line) => '\t'.repeat(inside)
const TOKENS = /(#.*)|(@\w+|\b(?:extends|class_name|const|var|func|return|not|if|else)\b)|(\bX\b)|("[^"]*"|\b\d+\b)/g
const paint = ({ code }: Line) => code.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
  .replace(TOKENS, (all, comment, keyword, x) => comment ? `<i>${all}</i>` : keyword ? `<b>${all}</b>` : x ? `<b class="x">${all}</b>` : `<u>${all}</u>`)
</script>

<template>
  <div class="gd">
    <div v-for="(line, index) in lines" :key="index" class="line" :class="{ empty: !line.code, later: line.later, stopped: line.stopped }" :style="{ '--tabs': line.inside ?? 0 }">
      <template v-if="marks && line.name">
        <i v-if="marks[line.name]" class="dot" :class="{ same: !marks[line.name].changed }" />
        <code>{{ tabs(line) }}<span tabindex="0" class="mark" :class="{ now: marks[line.name]?.now, changed: marks[line.name]?.changed, same: marks[line.name]?.changed === false, pointed: pointed === line.name }"
          @pointerenter="pointed = line.name" @pointerleave="pointed = undefined" @focus="pointed = line.name" @blur="pointed = undefined" v-html="paint(line)" /></code>
      </template>
      <template v-else-if="line.error">
        <code>{{ tabs(line) }}<span class="wrong" v-html="paint(line)" /></code>
        <p>Error: {{ line.error }}</p>
      </template>
      <code v-else>{{ tabs(line) }}<span v-html="paint(line)" /></code>
    </div>
  </div>
</template>

<style scoped>
.gd { --tab: 28px; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; }
.line { position: relative; }
/* What wraps is indented by one more tab than the line itself, marked or not, and is
   more than its last character. */
code { --hang: calc((var(--tabs) + 1) * var(--tab)); display: block; white-space: pre-wrap; overflow-wrap: anywhere; text-wrap: pretty; tab-size: var(--tab); padding-left: var(--hang); text-indent: calc(-1 * var(--hang)); font: inherit; min-height: 24px; }
.line code > .mark { width: max-content; max-width: calc(100% + var(--tab) + 10px); padding-left: calc(5px + var(--tab)); text-indent: calc(-1 * var(--tab)); margin-right: -12px; }
.empty { height: 12px; }
.empty code { min-height: 0; }
.line .dot { position: absolute; left: 0; top: 4px; }
code :deep(b) { font-weight: 800; color: var(--word); }
code :deep(:is(u, .x)) { text-decoration: none; color: var(--value); }
code :deep(i) { font-style: normal; color: var(--quiet); }
code .now.changed :deep(*), .stopped code :deep(*) { color: inherit; }
.later { visibility: hidden; }
.stopped code { color: var(--quiet); }
.stopped .mark { outline: 2.5px dotted var(--print); outline-offset: -1.25px; }
.wrong { text-decoration: underline wavy var(--x-signal) 2px; text-underline-offset: 5px; text-decoration-skip-ink: none; }
/* Not a part of the script, so it is not copied along. */
p { margin: 6px 0 0 calc(var(--tabs) * var(--tab)); font: 500 15px/22px var(--vp-font-family-base); font-stretch: normal; user-select: none; }
</style>
