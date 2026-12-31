import type { Element, ElementContent } from 'hast'
import type { ShikiTransformer } from 'shiki'

// The colours of code: tints of acid on ink, by day and by night.
export const xenoCode = {
  name: 'xeno',
  type: 'dark' as const,
  colors: { 'editor.background': '#10231f', 'editor.foreground': '#eef4e2' },
  tokenColors: [
    { scope: ['comment', 'punctuation.definition.comment'], settings: { foreground: '#8fa598' } },
    { scope: ['keyword', 'storage', 'keyword.language', 'constant.language', 'keyword.control'], settings: { foreground: '#d7f04a' } },
    { scope: ['keyword.operator', 'punctuation'], settings: { foreground: '#b9c9bb' } },
    { scope: ['entity.name.type', 'support.class', 'entity.name.type.class', 'support.type', 'storage.type.class'], settings: { foreground: '#d7f04a' } },
    { scope: ['string', 'punctuation.definition.string', 'constant.character'], settings: { foreground: '#edf8b4' } },
    { scope: ['constant.numeric'], settings: { foreground: '#edf8b4' } },
    { scope: ['entity.name.function', 'support.function', 'meta.function-call entity.name.function'], settings: { foreground: '#eef4e2' } },
    { scope: ['variable.other.nodepath', 'string.quoted.nodepath', 'meta.literal.nodepath', 'constant.character.escape', 'support.variable'], settings: { foreground: '#edf8b4' } },
    { scope: ['entity.name.function.decorator', 'storage.modifier'], settings: { foreground: '#edf8b4' } },
  ],
}

// A line of code that is too long wraps, and what wraps is indented further than the
// line itself. For that, style.css has to know how many tabs a line starts with, and
// every line has to be a block. Its line break moves into it, so that it can still be
// copied and there is no empty line between two of them.
export const wrapLines: ShikiTransformer = {
  name: 'xeno:wrap-lines',
  code(code) {
    const lines: Element[] = []
    for (const child of code.children) {
      if (child.type === 'element') lines.push(child)
      else if (child.type === 'text') lines.at(-1)?.children.push(child)
    }
    for (const line of lines) {
      const tabs = /^\t*/.exec(textOf(line))![0].length
      if (tabs) line.properties.style = `--tabs: ${tabs}`
    }
    code.children = lines
  },
}
const textOf = (node: ElementContent): string => (node.type === 'text' ? node.value : node.type === 'element' ? node.children.map(textOf).join('') : '')
