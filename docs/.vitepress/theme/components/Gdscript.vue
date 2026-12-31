<script setup lang="ts">
// A few lines of GDScript, set straight on the page. A line that takes part in a
// change is marked the way its part of the picture is, and pointing at one points
// at the other. A line that the editor would not take is underlined, with what it says.
// A call with its function on a row of its own is one line here, so it is marked as one.
import type { Mark } from './steps'

export interface Line {
  /** May have several rows, with tabs from where the line starts. */
  code: string
  /** Which part of the graph this line is. */
  name?: string
  /** Whether it is inside a function. Its mark goes into the room that the tab leaves. */
  inside?: boolean
  /** What is wrong with this line, in the words of Godot's editor. */
  error?: string
}
defineProps<{ lines: Line[]; marks?: Record<string, Mark> }>()
const pointed = defineModel<string>('pointed')

const TOKENS = /(#.*)|\b(extends|var|func|return|not)\b|(\bX\b)|("[^"]*"|\b\d+\b)/g
const paint = (code: string) => code.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
  .replace(TOKENS, (all, comment, keyword, x) => comment ? `<i>${all}</i>` : keyword ? `<b>${all}</b>` : x ? `<b class="x">${all}</b>` : `<u>${all}</u>`)
// The tabs are real, so that the script can be copied, but take up no room: the style
// below puts every row where it belongs, also when it wraps.
const rows = ({ code, inside }: Line) => code.split('\n').map((row) => {
  const [tabs] = /^\t*/.exec(row)!
  return `<span class="row" style="--tabs: ${tabs.length}">${inside ? '\t' : ''}${tabs}${paint(row.slice(tabs.length))}</span>`
}).join('')
</script>

<template>
  <div class="gd">
    <div v-for="(line, index) in lines" :key="index" class="line" :class="{ empty: !line.code, inside: line.inside }">
      <template v-if="marks && line.name">
        <i v-if="marks[line.name]" class="dot" :class="{ same: !marks[line.name].changed }" />
        <code><span tabindex="0" class="mark" :class="{ now: marks[line.name]?.now, changed: marks[line.name]?.changed, same: marks[line.name]?.changed === false, pointed: pointed === line.name }"
          @pointerenter="pointed = line.name" @pointerleave="pointed = undefined" @focus="pointed = line.name" @blur="pointed = undefined" v-html="rows(line)" /></code>
      </template>
      <template v-else-if="line.error">
        <code class="wrong" v-html="rows(line)" />
        <p>Error: {{ line.error }}</p>
      </template>
      <code v-else v-html="rows(line)" />
    </div>
  </div>
</template>

<style scoped>
.gd { --tab: 28px; font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; }
.line { position: relative; }
.inside { padding-left: var(--tab); }
code { display: block; white-space: pre-wrap; tab-size: 0; font: inherit; }
/* What wraps is indented by two more tabs, as in the docs. */
code :deep(.row) { display: block; padding-left: calc((var(--tabs) + 2) * var(--tab)); text-indent: calc(-2 * var(--tab)); }
.empty { height: 12px; }
.line .dot { position: absolute; left: 0; top: 4px; }
code :deep(b) { font-weight: 800; color: var(--word); }
code :deep(:is(u, .x)) { text-decoration: none; color: var(--value); }
code .now.changed :deep(*) { color: inherit; }
code :deep(i) { font-style: normal; color: var(--quiet); }
.wrong { text-decoration: underline wavy var(--x-signal) 2px; text-underline-offset: 5px; text-decoration-skip-ink: none; }
/* Not a part of the script, so it is not copied along. */
p { margin: 6px 0 0; font: 500 15px/22px var(--vp-font-family-base); font-stretch: normal; user-select: none; }
</style>
