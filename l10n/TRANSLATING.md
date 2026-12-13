# Translating pbui

pbui shows its menus in the language KOReader is set to. So far it has English, German,
French, Spanish, Russian and Arabic. Help with any of these, or with a new language, is
welcome.

## Fixing or finishing a language

Each language has its own folder here, named with KOReader's code for it: German is in
**de**, Brazilian Portuguese would be in **pt_BR**. The translation is the file
**pbui.po** inside it.

The easiest way to edit it is [Poedit](https://poedit.net), which is free: open the file,
change what you like and save. A text editor works too. Then send your changes as a pull
request on GitHub.

A few things to keep in mind while translating:

**pbui follows PocketBook's own reader.** pbui copies the reader that comes with
PocketBook's e-readers, so wherever that reader shows the same text, pbui uses its exact
words. Those lines have a comment mentioning the firmware. Leave them as they are unless
they're wrong, and if you do change one, add a note to its comment saying why.

**Some lines were translated by AI.** Where PocketBook's reader has nothing to borrow,
the translation was done by AI, and the line's comment says "pbui: own translation". A
native speaker checking these is the most useful help of all. Poedit shows each line's
comment beside it, or search the file for "own translation".

**A line can be left empty.** An empty line uses KOReader's own translation of the same
text, or English if KOReader has none. Fill it in only when pbui should say something
different from KOReader.

**Keep the placeholders.** Some lines contain markers such as `%1` or `%2`, which pbui
replaces with a name or a number. Keep each one, though you can move it to wherever it
fits your sentence. Markers with a letter, such as `%A` or `%H`, are parts of a date or
time (the weekday, the hour).

## Trying it on your e-reader

When Poedit saves, it also writes a compiled copy beside the file, called **pbui.mo**.
Connect your e-reader and copy that file into the same language's folder inside the
installed plugin: on a PocketBook, that's **applications/koreader/plugins/pbui.koplugin/l10n**
(other e-readers keep KOReader's plugins folder elsewhere). Then restart KOReader.

## Adding a language

Open an issue saying which language you'd like to translate. We'll add its folder and
file, set up with the plural rules KOReader expects for that language, and you can then
translate it as above.

## For developers

pbui's code translates its text with the `_` from pbui/base/l10n rather than KOReader's
gettext, so that pbui's own translations come first. After adding or changing a string,
update the template and merge it into every language (this needs GNU gettext):

```sh
scripts/l10n.sh pot
scripts/l10n.sh update
```

The lint fails until the template is up to date.
