# A PocketBook UI plugin for KOReader

Do you like the Pocketbook UI? Would you just use the PocketBook reader app if you didn't 
also want to have access to all the plugins and features of Koreader? Are you all about those
statistics, or Calibre syncing or Koreaders measurably better performance?

Then this plugin is for you!

## Screenshots

| | | |
|:---:|:---:|:---:|
| ![Reader menu](docs/screenshots/reader-menu.png) | ![Contents](docs/screenshots/contents.png) | ![Notes](docs/screenshots/notes.png) |
| Tap the centre of the screen to open the reader menu, with the page slider and quick actions | Table of contents, alongside bookmarks, notes and book info | Notes and highlights for the book |
| ![Book info](docs/screenshots/book-info.png) | ![Text selection](docs/screenshots/selection.png) | ![Dictionary](docs/screenshots/dictionary.png) |
| Book info with cover, details and actions | Selecting text: note, dictionary, search highlight colours and the large stock drag handles! | Dictionary lookup panel. Save a translation as a note and it appears differently in the notes view |
| ![Highlight mode](docs/screenshots/highlight-mode.png) | ![Page layout](docs/screenshots/page-layout.png) | ![Settings](docs/screenshots/settings.png) |
| Highlighter mode for marking passages as you read | Page settings: line spacing, margins, hyphenation and font size | and just because you probably don't believe it's KOReader heres the full settings menu - accessed just the same way |

## Installing it

I've written this assuming you already have KOReader running on your PocketBook. If you
don't, follow [KOReader's own PocketBook guide](https://github.com/koreader/koreader/wiki/Installation-on-PocketBook-devices)
first and come back once you can open a book in it. I use it with KOReader v2026.07.2, so
that's the version I know it works with.

1. **Get the plugin.** Go to the [latest release](https://github.com/cooperaj/pbui.koplugin/releases/latest),
   download `pbui.koplugin.zip` from its **Assets**, and unzip it on your computer. You'll
   get a folder called `pbui.koplugin`.
2. **Plug your PocketBook into your computer** with its USB cable and choose
   **PC link** (or similar) when the reader asks. It shows up as a drive.
3. **Copy the folder across** into `applications/koreader/plugins/` on that drive. You
   should end up with `applications/koreader/plugins/pbui.koplugin/main.lua`. If you see
   `pbui.koplugin/pbui.koplugin/` instead, you've got one folder too many; move the inner
   one up a level.
4. **Eject the drive** properly, unplug, and **open KOReader**. If it was already running,
   close it and start it again so it picks the plugin up.
5. **Open a book.** That's it: the reading screen should look like the screenshots above.
   Tap the middle of the page for the menu.

### Updating

Download the newest release, delete the old `pbui.koplugin` folder from the plugins folder,
and copy the new one in its place. Your settings are kept by KOReader, so they survive
the swap.

### Changing your mind

Everything KOReader can do is still there under the menu's **Settings**. To go back to
plain KOReader, go to **Settings → Tools → More tools → Plugin management** and untick
**PocketBook UI**, then restart KOReader. Or just delete the `pbui.koplugin` folder. Your
books, highlights and reading progress all stay where they are, since they belong to
KOReader, not the plugin.

## Development

To run it in KOReader's emulator, build the emulator in a KOReader checkout, then add the
folder that holds this checkout to `extra_plugin_paths` in the emulator's
`settings.reader.lua`:

```lua
["extra_plugin_paths"] = { [1] = "/home/you/Projects" },
```

`scripts/emulator.sh` runs it at half the captures' size (632×840), or with `--full` at
1264×1680, 300 dpi. `KOREADER_DIR`
points it at the KOReader checkout (default `~/Projects/koreader`).

`scripts/test.sh` runs the emulator tests in `tests/drive/` (several at once, each with its
own KOReader home under `build/home`) and the linter. While working on one part, name its
tests to run just those: `scripts/test.sh search comment`. Run them all before committing
a feature.

## Licence

MIT
