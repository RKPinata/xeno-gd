<script setup lang="ts">
// The example game, exported from Godot by `npm run demo`. It is 11 MB, so it
// waits for a click. Without the export there is a recording.
import { withBase } from 'vitepress'
import { onMounted, ref } from 'vue'

declare const __HAS_DEMO__: boolean
const available = __HAS_DEMO__
const playing = ref(false)
const video = ref<HTMLVideoElement>()
onMounted(() => {
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) video.value?.play().catch(() => {})
})
</script>

<template>
  <figure class="demo">
    <iframe v-if="playing" :src="withBase('/demo/index.html')" title="The example game" allow="fullscreen" />
    <button v-else-if="available" class="poster" type="button" @click="playing = true">
      <img :src="withBase('/example.webp')" alt="The example game. On the left, X-shaped enemies. On the right, a diagram of the game's values and effects." width="1200" height="675" loading="lazy">
      <span class="play"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 4.500v15L20 12z" /></svg>Play, 11 MB</span>
    </button>
    <video v-else ref="video" :poster="withBase('/example.webp')" width="1200" height="674" muted loop playsinline controls>
      <source :src="withBase('/example.mp4')" type="video/mp4">
    </video>
  </figure>
  <p v-if="!available" class="note">This is a recording. To play the game, run it from the repository.</p>
</template>

<style scoped>
.demo { position: relative; margin: 28px 0; aspect-ratio: 16 / 9; border-radius: 18px; overflow: hidden; background: #10231f; }
iframe, img, video, .poster { display: block; width: 100%; height: 100%; border: 0; }
.poster { position: relative; padding: 0; }
.play { position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%); display: flex; align-items: center; gap: 10px; min-height: 60px; padding: 0 28px 0 22px; border-radius: 30px; background: var(--x-signal); color: var(--x-ink); font-weight: 700; font-size: 18px; white-space: nowrap; transition: transform 0.15s; }
.play svg { width: 26px; fill: currentColor; stroke: currentColor; stroke-width: 2; stroke-linejoin: round; }
.poster:hover .play { transform: translate(-50%, -50%) scale(1.06); }
.poster:focus-visible { outline: 4px solid var(--x-signal); outline-offset: -4px; }
.note { margin-top: -14px !important; font-size: 15px; color: var(--vp-c-text-2); }
@media (prefers-reduced-motion: reduce) { .play { transition: none; } }
</style>
