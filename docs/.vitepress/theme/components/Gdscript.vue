<script setup lang="ts">
// A few lines of GDScript, of which those that are running light up.
defineProps<{ lines: { id?: string; code: string }[]; lit: Record<string, boolean> }>()

const TOKENS = /(#.*)|\b(var|func|return)\b|(\bX\b)|(\$\w+)|\b(\d+)\b/g
const paint = (code: string) => code.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
  .replace(TOKENS, (all, comment, keyword, x, path) => `<span class="${comment ? 'c' : keyword ? 'k' : x ? 'x' : path ? 'p' : 'n'}">${all}</span>`)
</script>

<template>
  <pre class="gd"><code><span v-for="(line, index) in lines" :key="index" class="line" :class="{ lit: line.id && lit[line.id] }" v-html="paint(line.code)" /></code></pre>
</template>

<style scoped>
.gd { margin-top: 22px; background: var(--code); color: #eef4e2; border-radius: 18px; padding: 16px 0; overflow-x: auto; font: 500 14px/1.8 var(--vp-font-family-mono); tab-size: 4; }
code { display: block; width: max-content; min-width: 100%; font-family: inherit; }
.line { display: block; padding: 3px 22px; transition: background 0.4s; }
.line.lit { background: #a34530; transition-duration: 0.04s; }
.line :deep(:is(.k, .x)) { color: #d7f04a; }
.line :deep(.c) { opacity: 0.65; }
.line :deep(.x) { font-weight: 800; }
.line :deep(:is(.p, .n)) { color: #edf8b4; }
@media (max-width: 859px) { .gd { margin-top: 14px; padding: 10px 0; font-size: 12px; line-height: 1.6; border-radius: 14px; } .line { padding: 2px 16px; } }
</style>
