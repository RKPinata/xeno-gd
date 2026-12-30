<script setup lang="ts">
// A few lines of GDScript, set straight on the page. A line that takes part in a
// change is marked the way its part of the picture is, and pointing at one points
// at the other.
import type { Mark } from './steps'

export interface Line {
  code: string
  /** Which part of the graph this line is. */
  name?: string
  /** Whether it is inside a function. Its mark goes into the room that the tab leaves. */
  inside?: boolean
}
defineProps<{ lines: Line[]; marks?: Record<string, Mark> }>()
const pointed = defineModel<string>('pointed')

const TOKENS = /(#.*)|\b(extends|var|func|return|not)\b|(\bX\b)|("[^"]*"|\b\d+\b)/g
const paint = ({ code }: Line) => code.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
  .replace(TOKENS, (all, comment, keyword, x) => comment ? `<i>${all}</i>` : keyword ? `<b>${all}</b>` : x ? `<b class="x">${all}</b>` : `<u>${all}</u>`)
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
      <code v-else v-html="(line.inside ? '\t' : '') + paint(line)" />
    </div>
  </div>
</template>

<style scoped>
.gd { font: 500 14px/24px var(--vp-font-family-mono); font-stretch: 80%; font-variant-ligatures: none; }
.line { position: relative; }
code { display: block; white-space: pre-wrap; tab-size: 28px; font: inherit; min-height: 24px; }
.empty { height: 12px; }
.empty code { min-height: 0; }
.line .dot { position: absolute; left: 0; top: 4px; }
code :deep(b) { font-weight: 800; color: var(--word); }
code :deep(:is(u, .x)) { text-decoration: none; color: var(--value); }
code .now.changed :deep(*) { color: inherit; }
code :deep(i) { font-style: normal; color: var(--quiet); }
</style>
