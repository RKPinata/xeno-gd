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
