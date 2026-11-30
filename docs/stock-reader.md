# The stock reader

What PocketBook's own EPUB reader (firmware 6.10, Era Color) looks like and does, and what
each part maps to in KOReader. Captured from the device in November 2026; the captures
and the reader's extracted QML are in `reference/` (not committed, see the README).

Sizes come from the reader's QML (`reference/reader-qml/`, shared values in
`common-resources/global_values.js`). Icons are the system theme's, by name.

## Order of work

1. The menu: toolbar and bottom panel over the page, opened by a tap in the middle, and
   the slider's preview-then-jump.
2. The system panel, with the gear opening KOReader's settings in the system settings
   style (sub-pages, switches, choice popups, a back chevron).
3. Settings and Rotate sheets.
4. Contents screen: contents, bookmarks, info, then notes.
5. Reading page: bookmark flag, footer lines, status bar.
6. Selection and highlight popup, dictionary mode and panel, the comment dialog, search
   box.
7. Lower: the notes filter and sort, a notes row's long-press menu, Note mode (marker,
   comment and eraser), Customize controls, the keyboard; the notes' text size later.

Left out: Voice, the morphology banner, the `◀7` markers, gestures beyond the centre tap.

The book's title is always the one in its metadata; only a book without one shows its
file's name, with the extension (`pbui/book.lua`).

## Reading page

`reading-page`, `reading-page-bookmarked`, `reading-page-statusbar`

- Text only. A page counter, `7 / 194`, is centred at the bottom.
- A bookmarked page shows the theme's `bmk_flag` in the top-right corner, at its natural
  size, dp(7) in from the right (`PageDecorator.qml`), below the status bar while it shows.
  KOReader: `ReaderDogear`, its icon replaced (`pbui/bookmarkflag.lua`).
- Display settings can add the system status bar at the top (clock, Wi-Fi, frontlight,
  battery), which takes space from the text, and a second footer line,
  `174 pages to next chapter` (`Pager.qml`: in the bottom dp(42), the counter dp(19)
  from the bottom and this line dp(2) from it; either alone is centred). The status bar's
  ﹀ opens the system panel.
- Tapping the middle opens the menu; tapping towards the right turns the page. Tapping a
  highlight does nothing special.

## Menu

`reader-menu`, `landscape-menu`, `slider-dragging`

Drawn over the page; the text doesn't move.

- Top: the system status bar, then a toolbar: back, contents, the book's title, search,
  bookmark (toggles the page's bookmark).
- Bottom panel: Settings, Rotate, Note, Dictionary, Voice; a page slider; the page counter.
  In landscape the same, wider, with the title centred.
- While the slider is held, the buttons give way to the chapter title and the page it
  would go to (`121 / 194`), the track fills to the finger and the handle hides. The page
  behind doesn't change until it's let go.
- After using the slider, `◀7` or `7▶` sometimes shows in a bottom corner. Tapping it
  did nothing we could see, so it's left out for now.

| Stock | KOReader |
|---|---|
| Back | Exit KOReader, back to the device's library |
| Contents | The contents screen below |
| Search | `ReaderSearch` |
| Bookmark | `ReaderBookmark` toggle |
| Settings, Rotate | The bottom sheets below |
| Note | Note mode, below: marker, comment and eraser on highlights; pencil and snapshot left out |
| Dictionary | Dictionary mode, below |
| Voice | PocketBook's TTS; no equivalent, left out |

KOReader's own menus stay reachable the way KOReader reaches them: a tap at the top of the
page (KOReader's top zone, the middle half across, or a swipe down if it's set to swipes)
opens KOReader's settings laid out like the system's (below), in place of KOReader's menu.

## System panel

`system-panel`, `system-panel-more`, `system-panel-customize`, `system-settings`,
`system-settings-sub`,
`system-settings-gestures`, `system-settings-gestures-2`, `system-settings-choice`

The ﹀ in the status bar (with the menu open) drops down the system's control panel over
the top of the screen, the menu faded below it.

In the plugin, on a PocketBook, every ﹀ (the page's status bar, the menu's, the Contents
screen's) opens the firmware's own panel over KOReader (libinkview's `OpenControlPanel`,
`pbui/systempanel.lua`), as the stock reader does: changes made in it are the system's and
persist. A copy of it drawn by the plugin (`pbui/panel.lua`) set the light through the same
firmware functions, but the system panel keeps its own Auto settings and put them back when
KOReader exited. The copy, as described below, is what opens off a PocketBook; there its gear
opens KOReader's settings and its ··· the custom controls.

- Header: the full date and time, a gear (settings) and ··· (more).
- Round toggles, black when on: Wi-Fi, Bluetooth, Dark mode, Flight mode, Sync.
- Frontlight on/off, then Brightness and SMARTlight (warmth) sliders, each with an Auto
  box. A ︿ at the bottom closes it.

| Stock | KOReader |
|---|---|
| Wi-Fi | Wi-Fi on/off |
| Bluetooth | None |
| Dark mode | Night mode, kept the same as the system's DARKmode both ways (libinkview's `hw_*screen_mode_inverted`): taken when a book opens and on waking, set on every change |
| Flight mode | Wi-Fi off, perhaps; to decide |
| Sync | Progress sync (KOSync) |
| Frontlight, Brightness, SMARTlight | The frontlight, its brightness and warmth |
| Auto | The firmware's own Auto flags (libinkview's `hw_*frontlight*auto*`); off a PocketBook, warmth's is the auto warmth plugin. As for the firmware's own apps (its slideshow does the same), the system panel puts its Auto settings back when KOReader exits, while a brightness or warmth set meanwhile is kept |
| Gear | KOReader's settings, laid out like the system's (below) |
| ··· | "Customize controls": choose which KOReader actions (Dispatcher) are toggles |

`system-panel-more`: ··· opens a small popup with one entry, "Customize controls", for
choosing the panel's toggles. In the plugin, users choose from KOReader's actions, so
anything KOReader can do can sit in the panel.

`system-settings`: the gear opens the system's settings: a home button and "SETTINGS"
header, then rows of icon, label and "…". The plugin opens KOReader's settings here
instead, in the same style: the main menu's tabs as rows, their menus as pages under
them. With the customisable toggles, this is how every KOReader menu stays reachable.
The system's settings have no way back to the book on screen, so the plugin's put a back
chevron where the home button is, returning to the book. Its status bar has the system
panel's ﹀, as the system's settings do, opening the firmware's panel (whose own gear is the
way to the device's Settings; the plugin's settings have no row for them).

`system-panel-customize` (low priority): Cancel, "CUSTOMIZE CONTROLS" and ✓ across the
top; the five slots, each with a radio button to choose the one to change (the chosen
one framed); move left, move right, remove and reset; then a "REPLACE TO" list of the
actions, each with a round icon. In the plugin, the list is KOReader's actions.

`system-settings-sub`: sub-pages add a breadcrumb bar (`··· › Personalize ›`) under the
header. A row ends in "…" (opens a page: a KOReader sub-menu), a switch (a checkbox
item) or its current value in grey (an item that opens a chooser). That covers nearly
every kind of KOReader menu item.

`system-settings-choice`: a value row opens a popup beside it, pointing at the row: the
choices with radio buttons, the current one filled. The row stays as it was; everything
else fades. KOReader: menus that choose one of several values (radio items).

`system-settings-gestures`, `system-settings-gestures-2`: grey capitals headings
separate sections. Swipes left and up go forward a page, right and down go back;
dragging the left edge changes warmth and the right edge brightness, as KOReader already
does.

## The way back

`stock-jump-back`: after a jump far from where you were (a search, a link), and after
turning several pages quickly, two buttons at the bottom left: ↶ (`up_folder`) with the
page to go back to, and ×. ↶ goes back there; × forgets it (`BackFromLink.qml`, placed by
`PageDecorator.qml`: dp(5.87) in from the left and bottom, dp(46) high, 3 px borders, 6
while pressed, over the page whitened 60 %; hidden during a search).

In the plugin (`pbui/jumpback.lua`): the places come from KOReader's location stack
(ReaderLink: links, search, the contents and go-to-page add to it). As the stock reader's,
once shown the buttons keep that first place until ↶ goes back there, × forgets it, or
the page is reached another way; later jumps and turns don't change it. The
stock reader decides natively what counts as quick turning; here three turns in a row,
each within 1.5 s of the last (`JumpBack.QUICK_TURNS`, `QUICK_GAP`), keep the page they
started from.

## Gestures

Out of scope: gestures stay as KOReader has them, as configured in KOReader. The one that
matters is the tap in the middle of the page, which opens the plugin's menu.

## Contents screen

`contents`, `contents-bookmarks`, `contents-notes`, `contents-notes-expanded`,
`contents-notes-filter`, `contents-info`

Full screen: system status bar; a header `<TAB> / <BOOK TITLE>` in capitals, cut short with
"…"; four icon tabs with a line under the chosen one.

- Contents: chapter rows with page numbers; the current chapter white on black.
  KOReader: `ReaderToc`. `contents-nested`: chapters with sections have the theme's
  `plus`/`minus` before them, one level further in per depth (dp(24)); they start
  closed but for the current chapter's. A button between the page buttons reads
  EXPAND ALL while any are closed, COLLAPSE ALL once all are open; it isn't there
  without sections.
- Bookmarks: a filled bookmark icon, "Bookmark" and the page. KOReader keeps a snippet
  of text per bookmark, which could be shown instead.
- Notes: the header gains filter, sort and text size buttons. Rows have a ▶, an icon for
  the kind of note, the text fading out at the end and `→ 7`; a bar on the left in the
  highlight's colour. Open rows show the date and time, then the whole text. An
  "EXPAND ALL" / "COLLAPSE ALL" button at the bottom. KOReader: `ReaderAnnotation`.
  The filter (all notes, highlights, comments, screenshots, pencils, translations) is
  low priority.
- Info: the same book info page PBookOrbit copies, with a heart (KOReader: favorites)
  and a "CHOOSE ACTION" button.

### The notes' filter and sort

`contents-notes-filter`: the header's filter (`NotesFilterPopup.qml`, a TreePopup under its
button, the button inverted in a black circle while it's open): "FILTER BY", then All
Notes, Highlights (on colour screens a sublist by colour), Comments, Screenshots, Pencils
and Translations, each with a radio button, its icon and its count; the header's icon shows
the filter (`NotesComplexFilterReceipt.qml`), which goes back to All Notes each time the tab
is shown. The sort (`NotesSortButton.qml`, `NotesComplexSortReceipt.qml`, kept): by page
1-99 or 99-1, newest or oldest first, by chapter (by page under a heading per chapter, the
shared `SectionHeader`).

In the plugin (`pbui/notes.lua`, `pbui/filterpopup.lua`): as the stock reader's, with
KOReader's kinds: highlights without a note, highlights with one (Comments), and dictionary
notes (Translations); colours are KOReader's blue, purple, yellow and green. Screenshots and
Pencils are left out. The sort's popup is the stock real popup menu (`stock-notes-sort`):
text rows, the chosen one white on a rounded black block, dotted lines between the others.

### A notes row's long press

`stock-notes-row-menu`: a long press on a row in the notes tab opens a popup beside it,
pointing at the row (the firmware's popup menu: thick rounded border, dotted lines between
items, an icon before each): Add comment, Rename quote, Delete note, Select Multiple….
In the plugin (`pbui/notes.lua`): Delete note only, in the popup beside the row
(KOReader's `deleteHighlight`, the list redrawn without it). Add comment, Rename quote and
Select Multiple are left out: KOReader's annotations don't carry a second comment,
renaming the quote would change the highlighted text, and there's no multiple selection
to act on.

## Settings and Rotate

`settings`, `settings-font`, `settings-display`, `rotate`

Bottom sheets over the page with icon tabs; the chosen tab also shows its name.

- Page: three line spacings, three margins, a Hyphenation switch, and a font size slider
  with − and + and `10 pt`.
- Font: a scrolling list of fonts with radio buttons, and Regular, Italic and Bold
  buttons (greyed out when the font lacks them). KOReader has no italic setting for a
  whole book; Bold maps to font weight.
- Display: switches for Pages (the counter), Status Bar, Pages left until the end of
  chapter, and Built-in page numbering. KOReader: the footer's settings and reference
  page numbers.
- Rotate: one tab; four orientation tiles and an Auto switch for the motion sensor.

All of these are `ReaderConfig`/`ReaderFont` settings in KOReader. How the plugin maps
them (`pbui/options.lua`):

- Line spacing: 90, 100 and 120% (KOReader's small, medium and large). Margins: 5, KOReader's
  default (10 at the sides, 15 top and bottom) and 30. A book set to anything else shows
  none of the three chosen.
- Font size in real points, 6 to 40 as the firmware's: KOReader's size is scaled pixels
  (`Screen:scaleBySize`), so its default 22 comes out at about 11 pt on the captures' screen.
- Fonts: KOReader's list, sorted as its menu sorts them; there is no "default" entry.
  Italic is always greyed out; Bold is font weight +1, Regular 0.
- Pages, Pages left and Status Bar are drawn by the plugin on the reading page
  (`pbui/pageoverlay.lua`), as the firmware draws them, with the text making room by adding their
  height to KOReader's margins. Global settings (`pbui_pages`, `pbui_pages_left`,
  `pbui_status_bar`). Built-in page numbering is the page map's page labels, greyed out
  without one; the counter shows them when it's on.
- A fifth Display row, not the firmware's: KOReader status bar (`pbui_koreader_footer`,
  off by default). Off, KOReader's footer is hidden and taps on it turn the page; on, it
  shows as configured in KOReader's own menu, along the bottom under the page line.
  Its icon is the plugin's own (`icons/pbui_koreader_status_bar.svg`).
- Rotate's tiles are KOReader's rotation modes 0 to 3; Auto is the G-sensor
  (`ToggleGSensor`), shown only on devices that have one, with the firmware's smaller
  `rotate_N_g` tiles. Without one the firmware's larger `rotate_N` tiles are used.

## Note mode

`note`, `note-edit`, `note-colors`

From the menu's Note button (`reader-qml/notes/NotesModeView.qml`,
`notes/color/NotesColorModePanel.qml`): a toolbar replaces the status bar across the top
(dp(57), lines along its top and bottom). It holds marker, comment, pencil, eraser, snapshot
and the notes list, then a line, ? and ×. A bar dp(3) thick sits under the chosen tool. On
colour devices the marker's icon has an arrow and a dot of its colour, and a tap on the
marker while it's chosen opens the colour popup (`ChooseColorDialog.qml`, under the button
and pointing at it). The marker is chosen each time the mode is entered.

"Creating notes" (`NotesModeHelp.qml`) shows on entering until its "Do not show" is ticked,
and from ?. It has a row per tool, an icon and a line of text each, and only × closes it.

On the page (found on the device) nothing is dragged out: the tools work by taps.
- Marker: a tap on a word marks it. Comment: a tap on a word opens the comment dialog for it;
  CANCEL leaves nothing marked.
- With either, a tap on a mark opens a popup menu (`NotesModeMenu.qml`), centred on the page:
  Edit, Comment (View comment when it has one), Clean. Only Edit makes a mark span more than a word: the mark
  gets the selection's bar and handles to drag (the mark still drawn under them), and a
  square-bordered box of × ✓ and comment (`NotesConfirmationPanel.qml`, placed by
  `TextSelectionElements.qml`'s setApplyPanel). ✓ moves the mark; comment moves it and
  opens the comment dialog.
- Eraser: a tap on a mark removes it, without asking.
- The notes list opens the notes tab; closing it comes back to the mode.

In the plugin (`pbui/notemode.lua`, `pbui/notehelp.lua`, `pbui/colordialog.lua`,
`pbui/noteedit.lua`): as the firmware's, with KOReader's highlights as the marks and their
notes as the comments. The toolbar has marker, comment, eraser and the list, spread as the
firmware spreads four buttons. The pencil and snapshot are left out, as the firmware leaves
the pencil and eraser out on devices without a pen. The help keeps the rows for those tools,
its eraser text without "pencil lines". The marker's colour is the selection popup's.
Long presses do what taps do; swipes and the page keys turn pages. Edit is only for books
KOReader lays out itself. The mark menu's View comment shows the comment (the dialog's View
state, DELETE | EDIT), as a margin icon's tap does; Edit and View comment are separate items,
as the firmware's. The snapshot tool is planned (docs/snapshot-plan.md).

## Note icons

`highlight-note-icon`, `note-icon-tap`, `note-icon-hold`, `dict-note-icon-tap`,
`dict-note-icon-hold`, `dict-note-icon-hold-full`, `stock-margin-icons`

Every note on the page has an icon at the screen's left edge (`notes/NotesIcons.qml`, in
`PageDecorator.qml`), level with the note's first line, while reading and in note mode
(where it stays at the screen's edge while the page is smaller): a comment's
(`reader_marks_notes_icons_comment`), a saved translation's (`…_translation`), a
screenshot's (`…_snapshot`, `…_snapshot_comment`), a pencil note's (`…_pen*`). A marker
alone has none. The icon at its size inside a black frame defaultBorderWidth (dp(3))
thick, over the page lightened by half: the page shows through the icon's light parts.
Pressed, its `_inv` version.

- A tap shows the note: a comment in the comment dialog's View state (DELETE | EDIT, no
  keyboard); a saved translation in ViewTranslation (its translation alone, in a bordered
  box). DELETE there removes only that part: a translation's word and context stay a
  saved translation (`stock-dict-note-deleted`).
- A long press opens a menu beside the icon, pointing at it, everything else faded:
  for a comment View comment, Edit comment, Delete comment, Edit borders, Add pencil, Add
  screenshot, Delete note; for a saved translation Edit saved translation (while it has
  one), Edit context and Delete context (while it has a context), Delete note.

In the plugin (`pbui/noteicons.lua`; the kinds in `pbui/notekinds.lua`, the dialogs in
`pbui/notedialogs.lua`, changes in `pbui/annotations.lua`, a saved translation's parts in
`pbui/dictnote.lua`): as the firmware's, from KOReader's own highlight boxes. The device's
theme icons come with their transparent pixels white, so the icon is drawn as ink alone
(`Draw.iconInk`). Add pencil is left out (KOReader has no pencil); Add screenshot comes with
the snapshot tool. A saved translation with neither part left is deleted: the firmware keeps
the word, but all it offers then is the word's audio, which KOReader hasn't.

## Dictionary

`dictionary`, `dictionary-word`

- Dictionary turns on a mode (with a one-time explanation dialog) where a single tap on a
  word looks it up. KOReader needs a long press; the plugin can send taps to the lookup
  while the mode is on.
- The definition is a panel docked at the bottom, even over the word (in dictionary mode
  it goes to the top for a word in the lower half: `DictionaryView.qml`'s `isOnTop`), the word underlined in the
  text. Its toolbar: speak (leave out), the word with a pencil (left out), marker, choose dictionary,
  pin (mode only), ··· and exit. KOReader: `DictQuickLookup`.
- What the stock buttons do (`Dictionary.qml`, `DictionaryMain.qml`), and what the plugin maps
  them to (`pbui/dictionary.lua`). The stock reader calls all of this "translation"; the
  plugin says definition, dictionary and note, as KOReader does.
  - Pencil, or a tap on the word (`DictionaryWordEdit.qml`): a row above the keyboard with
    the word, over a list of the dictionary's lexemes for what's typed. KOReader's
    dictionaries have nothing like it (a pattern search through sdcv was tried, and isn't
    close), so the plugin leaves the pencil out and a tap on the word does nothing.
  - Marker: saves the word to the notes. When the word's entry has several parts, it asks
    which (`TranslationSelectionPanel.qml`: a select-all box, "Select translation to save
    to your Notes (n)", ✓; the senses under grey italic parts of speech, each with a box).
    When the word has a saved note, it's the remove marker, which deletes it after asking.
    The stock notes keep the parts apart (the `stock-translation-notes` capture: the word;
    each sense under the dictionary icon; the text around the word, the word inverted,
    under the quote icon). KOReader's dictionaries give one block per word, so only GCIDE's
    are split (`pbui/gcide.lua`: an entry per paragraph, its part of speech in red
    italics, numbered senses), with the choice in `pbui/defselect.lua`; for any other
    dictionary the whole definition is saved. The note is a KOReader highlight whose
    note is plain text (the senses, then the text around the word); the parts are also kept
    in the highlight's `pbui_dict`, for the notes tab to show as the stock notes, while
    the note is as saved.
  - Choose dictionary (`ChooseDictionary.qml`): every installed dictionary, the current one
    underlined; the choice is kept and the word looked up in it ("%1 was chosen"). The
    plugin: KOReader's enabled dictionaries; the one chosen becomes the book's preferred
    dictionary (KOReader's `preferred_dictionaries`), and its definition is shown.
  - ··· (`DictionaryMorePopup.qml`, a TreePopup): font size of the translation (a slider
    over the header: −, slider, +, "11pt", ✓), volume of pronunciation (left out), and "Save
    translation as a note" opening four choices: only the word; word and translation; word
    and context; word, translation and context. The plugin adds More, a submenu like the
    last, with KOReader's extras: Wikipedia, Translate, Search (in the book), Copy.
  - Left out: the speaker, its volume, pinch to change the size, the tips and the morphology
    download offer.
- Dictionary mode (`DictionaryView.qml`; in the plugin `pbui/dictmode.lua`): the menu's
  Dictionary button turns it on, with the stock message once each time a book is opened
  until "Got it. Do not show this message again" is ticked (`DictionaryModeNotification.qml`,
  `pbui/dictnotice.lua`; "translate" said as "look it up"). A tap on a word looks it up (the
  plugin selects it as KOReader's long press does); a tap on the page closes the panel and
  stays in the mode; long presses do nothing; a page turn closes the panel. The pin
  (`dic_sticked`, the stock lock view) keeps the panel through taps on other words, which
  it then shows, and through page turns. The panel's exit icon leaves the mode. While it's
  on, every tap goes to it, as the stock tapInterceptor takes them: the menu opens again
  once it's left. In the mode the panel goes to the top for a word in the lower half
  (`isOnTop`), pinned or not; the pin only decides whether a tap on the page closes it or
  looks up the word tapped. Left out: the stock reader lays the page out above a pinned
  panel, which in KOReader means laying the whole book out again at each pin and unpin.
- Wikipedia and KOReader's no-results offers keep KOReader's windows. Not yet: the stock
  look for the remove-note question and the dictionary list.

## Selection

`selection`, `highlight-hold`

A long press selects a word, with handles at each end, and opens a popup above it
pointing at the selection: comment, marker, web search, dictionary; then four highlight
colours, the current one ringed. On the device they are blue, pink, yellow and green.
KOReader: `ReaderHighlight`'s dialog, with its own colours chosen to match.

`highlight-hold`: a long press on an existing highlight opens the same popup with its
handles, the ring on the highlight's colour, and a bin after the colours to delete it.
KOReader: the dialog for an existing highlight (colour, delete, note).

In the plugin (`pbui/selection.lua`, `pbui/selectionpopup.lua`), from
`TextSelectionColorPanel.qml`, `ColorPalette.qml` and `TextSelectionElements.qml`:
- A long press on a word or a dragged selection opens the popup (not the dictionary); a
  long press or tap on a highlight opens it with the bin, note or not (its note is
  reached from the comment button, as the stock comment is, not KOReader's note viewer). KOReader's grey fill is never drawn (only its Select mode keeps it); from the
  moment the long press selects a word, the selection is marked by a dp(3.68) bar under each line and `social_highlighter_first` handles at its ends.
- Top row: comment, ··· (in the pen's place: KOReader's highlight menu as the firmware's
  popup menu, without Highlight, Add note and Dictionary; Style and Details first for a
  highlight), web search
  (Google in the browser), dictionary. Colours: KOReader's blue, purple, yellow, green;
  the chosen one becomes the default and is ringed next time, as the firmware's
  `marker_color`.
- The handles drag (within half a handle's size), in A2 with the panel hidden, the
  selection snapping to words as it follows; on release the marks settle and the panel
  returns. A highlight's ends move the same way, except in PDFs. Not yet: holding a
  handle at the page's edge to turn the page (the firmware's holdPointer).

## Comment dialog

`stock-comment-view`

The selection popup's comment button opens the stock comment dialog
(`reader-qml/notes/NotesViewComment.qml`) over the faded page, above the system keyboard:
a thick black rounded border; "Comments" in bold with ✕, over a line; a bordered text box;
on colour devices the four highlight colours, the highlight's ringed; then CANCEL | SAVE
across the bottom, split by a line, SAVE greyed until there's text. KOReader: the note
editor `ReaderHighlight:editNote` opens (an `InputDialog`), from `addNote` for a new
selection and `editNote` for a highlight.

Its states: Create (empty); View (the comment shown, with Delete and Edit); Edit (CANCEL,
Delete, SAVE); and ViewTranslation, EditTranslation and EditContext for a saved
translation's parts ("Saved translation", "Edit saved translation", "Edit context").
In the plugin (`pbui/commentdialog.lua`, opened by `pbui/notedialogs.lua`, its states by
the firmware's names): the popup's comment button opens it, Create for a selection or a highlight without a comment, Edit (prefilled,
DELETE | SAVE) for one with a comment, as the stock reader goes straight to these from the
popup. SAVE saves a selection as a highlight in the colour chosen with the comment as its
note, or sets a highlight's note and colour (as KOReader's own note editor does); DELETE
removes the note and keeps the highlight; CANCEL and × leave a selection unsaved. After
the colours, ··· (the plugin's own) opens KOReader's extras from its note editor and text
box in the stock popup menu: Paste highlighted text, Paste, Copy all, Delete all, Undo
last deletion. View and ViewTranslation open from a note's margin icon (see Note icons),
EditTranslation and EditContext from their EDIT and the icon's menu. The keyboard is drawn
as the firmware's (see Keyboard).

## Keyboard

`stock-comment-view`

- The firmware draws its keyboard natively, not in QML, so it's measured from the capture:
  white, a black line along its top; a strip of word suggestions dp(49.7) high under it
  (empty until you type, `stock-keyboard-suggest`) and a #555555 line, the keys dp(9.2)
  below; keys dp(48.7) × dp(55.6), dp(8.3) apart and dp(9.66) from the edges,
  white with a 1 px #A3A3A3 border and dp(1.84) rounded corners; letters bold, about 10 pt;
  four rows (letters, then ?123, the globe, the space bar with the language in #555555,
  full stop and a black Enter). The theme has its icons (keyboard_shift, _caps_lock,
  _backspace, _language, _return, each with a pressed _inv).
- In the plugin (`pbui/keyboard.lua`): KOReader's keyboard drawn that way, while a book is
  open. English has the firmware's four rows and its two symbol pages
  (`pbui/keyboard_en.lua`, from `stock-keyboard-symbols` and `-symbols2`) in place of
  KOReader's layout; other languages keep KOReader's. Its SYM key reads ?123 (ABC on the
  symbols). Shift tapped once changes only the letters, for one letter; tapped twice (or
  held) it's caps lock, shown with keyboard_caps_lock (`stock-keyboard-caps`). Enter reads
  "Search" in the search bar. The suggestions strip is left out (KOReader has none): the
  black line, then the keys dp(9.66) below. The rest of its behaviour stays KOReader's
  (swipes, holds, every language).
- A pressed key keeps its look and gets a thick outline, in day and night mode (seen on
  the device, not captured).
- Not yet captured from the stock keyboard: a held key's popup and the globe's menu.

## Search

`search`, `search-results`

- The toolbar's search opens a bar (magnifier, text box, ✕) just above the system
  keyboard, with the page faded behind.
- Searching goes straight to the first match, white on black; other matches on the page
  aren't marked. A small bordered box in the bottom-right corner, beside the page
  counter, has previous, search again and next. KOReader: `ReaderSearch`, replacing its
  previous/next dialog with this box.
- In the plugin (`pbui/search.lua`): the toolbar's search opens the stock bar (measured
  from `search`: about dp(56.5) high, a dp(1.38) box with the magnifier, a line and the text,
  "Search" in grey while empty, × in a thin cell) above KOReader's keyboard over the faded
  page. Enter searches (KOReader's search, case-insensitive) and shows the stock box
  (`SearchView.qml`: dp(72) × dp(50.7) cells, a dp(2) border, dp(21) from the right and
  dp(5) from the bottom): ◀ and ▶ for the previous and next match, the magnifier reopening
  the bar with the text, a tap elsewhere leaving the search. The selection menu's Search
  (`ReaderSearch:searchText`) gets the box too. The stock reader steps through the matches
  one at a time and marks only the current one, white on black (`search-device-now`); so
  does the plugin for EPUBs, from KOReader's find all, starting at the first match on the
  page or after it. PDFs keep KOReader's search by page, its matches shaded as KOReader
  shades them.

## Dialogs

`contents-notes-filter`, `note`, `dictionary`

Popups have a thick black border with rounded corners, a title (capitals in menus) with a
✕, rows separated by thin lines, and often a "don't show again" choice. The page behind
is drawn faded. A pressed toolbar icon becomes white on a black circle.
