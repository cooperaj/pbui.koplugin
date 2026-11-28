# PocketBook UI for KOReader

A KOReader plugin that makes the reader look and work like PocketBook's own reader: its
menu, panels, settings, contents and selection tools. KOReader's other menus stay
reachable from it. The file manager is unchanged.

Work in progress.

## Development

Reference material is kept in `reference/`, which isn't committed. It holds PocketBook's
own files, so it never goes in the repo:

- `scripts/capture.sh <name>` saves what the PocketBook shows to
  `reference/captures/<name>.png`. It needs developer mode (root SSH over USB at
  192.168.205.1; `PB_HOST` changes that).
- `scripts/extract-reader.sh` copies the firmware's reader, its English strings and the
  shared PocketBook controls from the device, and extracts the reader's QML to
  `reference/reader-qml/` with `scripts/extract-qrc.py`.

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
