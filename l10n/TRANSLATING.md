# Translating pbui

pbui uses the language set in KOReader. It speaks English, German, French, Spanish,
Russian and Arabic, and other languages are welcome.

Each language has its own file, `l10n/<code>/pbui.po`, using KOReader's language codes
(`de`, `pt_BR`, `zh_CN`). To fix or finish a translation, edit that file in
[Poedit](https://poedit.net) or a text editor, then open a pull request. A few things to
know:

- **The wording follows PocketBook's own reader.** Where the stock reader shows the same
  text, pbui uses its words, so the two read alike. A `# firmware:` comment means the line
  came from the firmware. Keep it unless it's wrong, and if you change it, say why in the
  comment.
- **Some lines need a native speaker.** Text the firmware doesn't have was translated by
  AI and is marked `# pbui: own translation`. Reviews of these are especially welcome:
  `grep -n -A3 'pbui: own translation' l10n/<code>/pbui.po` lists them.
- **An empty translation is fine.** pbui then falls back on KOReader's own translation of
  the same text, and on English if KOReader has none. Leave a line empty unless pbui's
  wording should differ from KOReader's.
- **Keep the placeholders.** `%1` and `%2` stand for text filled in later (a name, a
  number) and can move within the sentence. `%A`, `%B`, `%H` and the like are date and time
  formats.

For a new language, open an issue or a pull request that adds it with
`scripts/l10n.sh new <code>`. That needs GNU gettext and a KOReader checkout (see
`KOREADER_DIR` in the [README](../README.md#development)), which provides the language's
plural rule. To try a translation on your device, compile it with
`msgfmt l10n/<code>/pbui.po -o pbui.mo` and copy that `pbui.mo` into the installed
plugin's `l10n/<code>/` folder.

In the code, text is translated with the `_` from `pbui/base/l10n`, not KOReader's gettext.
After adding or changing a string, `scripts/l10n.sh pot` updates the template (the lint
fails until it's run) and `scripts/l10n.sh update` merges it into every language.

The commands here run from the repository's top folder.
