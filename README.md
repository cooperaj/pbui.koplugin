# A PocketBook UI plugin for KOReader

Do you like the Pocketbook UI? Do you use the stock library app (or maybe another) and would you just use the PocketBook reader app if you didn't also want to have access to all the plugins and features of Koreader? Are you all about those statistics, or Calibre syncing or Koreaders measurably better performance?

Then this plugin is for you!

### __pbui__ is a full reader component and menu skin of KOReader. 
It implements many of the features the the PocketBook reader offers on top of KOReader.

* Most everything you'd expect to do in the stock PocketBook app, but in KOReader
* Tap in the centre to bring up the controls with text and view settings, rotation controls and, Note and Dictionary modes as well as the book menu and global search.
* Note mode lets you highlight/mark text with Pocketbook drag handles, add comments to those highlights and then view the results in the Notes tab.
* Dictionary mode lets you quickly tap on a word whilst reading to bring up the dictionary panel. You can highlight the word and attach notes as well as the dictionary definition to the annotation. They even appear differently in the Notes tab, just like on PocketBook's reader. The GNU Collaborative International Dictionary of English even gives you the option to pick the particular meaning to attach.
* Fully working table of contents, bookmarks, notes and information tabs under the book menu.

### With all the bells and whistles of the PocketBook UI. 

* The system menu at the top, just like it should be (PocketBook only, but don't feel left out if you don't have one - theres a version that offers KOReader control, and looks just the same, for you!)
* See a scrollbar? That means you can scroll it. Just jab your finger on there and drag*
* A fully skinned and animated PocketBook keyboard

\* There're some limitations on text entry boxes which don't scroll so smooth but everything else butter, well, at least as buttery as stock apps are.

### And even some added extras

* Improved KOReader performance on a number of PocketBook devices* (basically all the colour ones) - especially when using DARKmode/Night time mode.
* Fully realised PocketBook A2 drawing mode\** for anything you might drag or scroll.
* Read from the moment you switch on: with KOReader's Cover image set to save the page you're on as the power-off screen, that page stays up while KOReader starts and opens the book, instead of being cleared. (Settings → Tools → PocketBook UI, on by default.)
* Sync on wake: when the device wakes or a book opens with Wi-Fi idle, pbui connects to a known network in the background so plugins with automatic sync on (progress sync, BookOrbit) can send and fetch, then lets Wi-Fi go idle again. It never changes the system panel's Wi-Fi switch, and does nothing while that's off. (Settings → Tools → PocketBook UI, on by default.)
* Wi-Fi without the wait: KOReader's Wi-Fi toggle joins a known network in the background, without the system's network dialog and without freezing while it connects or disconnects. Turning it off leaves the system panel's Wi-Fi switch on, as the firmware's own apps do. (Settings → Tools → PocketBook UI, on by default.)

\* Most cases are fixed in current KOReader nightlies - but not all. Besides, that's not out yet.  
\*\* Its the fastest mode and the one stock apps use.

### So what doesn't it have?

* The file browser. I might get around to it, but I use [PBookOrbit](https://github.com/cooperaj/PBookOrbit) for that.
* A bunch of other KOReader dialogs and screens that you can find in the top menu - but why would you go there anymore.

## Screenshots

<p align="center">
  <img src="docs/screenshots/reader-menu.png" title="Reader menu" alt="Tap the centre of the screen to open the reader menu, with the page slider and quick actions" width="32%">
  <img src="docs/screenshots/contents.png" title="Contents" alt="Table of contents, alongside bookmarks, notes and book info" width="32%">
  <img src="docs/screenshots/notes.png" title="Notes" alt="Notes and highlights for the book" width="32%">
</p>
<p align="center">
  <img src="docs/screenshots/book-info.png" title="Book info" alt="Book info with cover, details and actions" width="32%">
  <img src="docs/screenshots/selection.png" title="Text selection" alt="Selecting text: note, dictionary, search, highlight colours and the large stock drag handles!" width="32%">
  <img src="docs/screenshots/dictionary.png" title="Dictionary" alt="Dictionary lookup panel. Save a translation as a note and it appears differently in the notes view" width="32%">
</p>
<p align="center">
  <img src="docs/screenshots/note-entry.png" title="Note entry" alt="Writing a note: the comment panel, its colours and the stock reader’s keyboard" width="32%">
  <img src="docs/screenshots/page-layout.png" title="Page settings" alt="Page settings: line spacing, margins, hyphenation and font size" width="32%">
  <img src="docs/screenshots/settings.png" title="Settings" alt="and just because you probably don’t believe it’s KOReader, here’s the full settings menu, accessed just the same way" width="32%">
</p>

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

`scripts/release.sh 1.0.0 notes.md` tags `main`, builds `pbui.koplugin.zip` from the tag and
publishes it as a GitHub release with those notes. Use `--build` in place of the notes file
to tag locally and build the zip without publishing.

## Licence

MIT
