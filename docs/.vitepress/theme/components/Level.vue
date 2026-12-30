<script setup lang="ts">
// The level of ink in a creature, as something to take hold of: a line from its
// side to a coral knob. Drag the knob, or use the arrow keys.
import { ref } from 'vue'

const { value, top, bottom, side, to } = defineProps<{
  value: number
  /** Where 100 and 0 are, in pixels from the top. */
  top: number
  bottom: number
  /** The side of the creature at this level, if it stands, and the knob, in pixels from the left. */
  side?: number
  to: number
}>()
const emit = defineEmits<{ write: [value: number] }>()
const held = ref(false)
let slip = 0

const y = () => bottom - (value / 100) * (bottom - top)
const grab = (event: PointerEvent) => {
  held.value = true
  slip = event.clientY - y()
  ;(event.currentTarget as HTMLElement).setPointerCapture(event.pointerId)
}
const drag = (event: PointerEvent) => { if (held.value) emit('write', ((bottom - (event.clientY - slip)) / (bottom - top)) * 100) }
const nudge = (event: KeyboardEvent) => {
  const by = { ArrowUp: 5, ArrowRight: 5, ArrowDown: -5, ArrowLeft: -5, PageUp: 25, PageDown: -25, Home: -100, End: 100 }[event.key]
  if (!by) return
  event.preventDefault()
  emit('write', value + by)
}
</script>

<template>
  <template v-if="side !== undefined">
    <div class="line" aria-hidden="true" :style="{ left: `${side - 24}px`, width: '24px', top: `${y()}px` }" />
    <div class="line above" aria-hidden="true" :style="{ left: `${side}px`, width: `${to - side}px`, top: `${y()}px` }" />
  </template>
  <div class="scale" aria-hidden="true" :style="{ left: `${to}px`, top: `${top}px`, height: `${bottom - top}px` }" />
  <div class="knob" :class="{ held }" tabindex="0" role="slider" aria-label="health" aria-orientation="vertical" aria-valuemin="0" aria-valuemax="100" :aria-valuenow="value"
    :style="{ transform: `translate(${to}px, ${y()}px)` }" @pointerdown="grab" @pointermove="drag" @pointerup="held = false" @pointercancel="held = false" @keydown="nudge">
    <i class="grip" /><slot />
  </div>
</template>

<style scoped>
/* Over the shadow, but its first bit is behind the creature, so that they meet. */
.line { position: absolute; z-index: -1; height: 2.5px; margin-top: -1.25px; background: var(--print); }
.line.above { z-index: 0; }
.scale { position: absolute; width: 2.5px; margin-left: -1.25px; background: repeating-linear-gradient(var(--print) 0 2.5px, transparent 2.5px 8px); }
.knob { position: absolute; left: 0; top: 0; width: 0; height: 0; cursor: grab; touch-action: none; user-select: none; }
.knob::before { content: ''; position: absolute; left: -28px; top: -28px; width: 56px; height: 56px; }
.grip { position: absolute; left: -12px; top: -12px; width: 24px; height: 24px; border-radius: 50%; border: 2.5px solid var(--print); background: var(--x-signal); }
.knob.held { cursor: grabbing; }
.knob:focus-visible { outline: 0; }
.knob:focus-visible .grip { outline: 2.5px solid var(--print); outline-offset: 4px; }
</style>
