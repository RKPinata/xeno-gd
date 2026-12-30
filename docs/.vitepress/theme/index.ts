import DefaultTheme from 'vitepress/theme-without-fonts'
import { useData, type Theme } from 'vitepress'
import { onMounted } from 'vue'
import '@fontsource/bagel-fat-one/latin.css'
import '@fontsource-variable/onest'
import '@fontsource-variable/martian-mono/wdth.css'
import ReactiveGraph from './components/ReactiveGraph.vue'
import GodotDemo from './components/GodotDemo.vue'
import Home from './components/Home.vue'
import { preloadPages } from './preload'
import './fonts.css'
import './style.css'

export default {
  extends: DefaultTheme,
  setup() {
    // A page that embeds the docs may say which theme it shows.
    const { isDark, site, theme: options } = useData()
    onMounted(() => {
      const { theme } = document.documentElement.dataset
      if (theme) isDark.value = theme === 'dark'
      const pages = options.value.sidebar.flatMap((group: { items: { link: string }[] }) => group.items.map((item) => item.link))
      preloadPages(site.value.base, ['/', ...pages])
    })
  },
  enhanceApp({ app }) {
    app.component('ReactiveGraph', ReactiveGraph)
    app.component('GodotDemo', GodotDemo)
    app.component('Home', Home)
  },
} satisfies Theme
