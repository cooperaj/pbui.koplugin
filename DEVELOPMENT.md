# Developing pbui

pbui is a KOReader plugin written in Lua. You can work on most of it on your computer, in
KOReader's emulator, and then try it on your e-reader to see how it looks and feels on a
real screen. Any e-reader that runs KOReader will do, though a PocketBook shows the most:
the faster drawing, the boot page and the Wi-Fi extras only work there.

## What you need

**A KOReader source checkout with its emulator built.** pbui runs inside KOReader, so its
scripts and tests run KOReader's emulator. Follow KOReader's
[building guide](https://github.com/koreader/koreader/blob/master/doc/Building.md) for
Linux or macOS, and stop once the emulator starts. I work against KOReader v2026.07.2,
so check out that tag if something doesn't behave.

**The linters.** Every test run ends by linting, and the lint fails if a tool is missing:

- [StyLua](https://github.com/JohnnyMorganz/StyLua) 2.6, which formats the code
- [luacheck](https://github.com/lunarmodules/luacheck) 1.2
- [selene](https://github.com/Kampfkarren/selene) 0.32
- Python 3, for a small check of our own
- GNU gettext, to build and check the translations

On Arch Linux, for example:

```sh
pacman -S stylua selene luacheck python gettext
```

**Bash and the usual command-line tools.** The scripts are shell scripts written on
Linux. They should run on macOS too, but that's untested.

## Setting up

The scripts need to know where your KOReader checkout is. Set **KOREADER_DIR** to it in
your shell's profile, or in front of each command:

```sh
export KOREADER_DIR=~/src/koreader
```

Then tell the emulator where to find the plugin. Open the emulator's settings file,
**settings.reader.lua**, which is in the **koreader** folder inside your checkout's
koreader-emulator folder (run the emulator once if it isn't there yet), and add the
folder that holds your pbui checkout to its plugin paths. If pbui is checked out at
~/src/pbui.koplugin, that's:

```lua
["extra_plugin_paths"] = { [1] = "/home/you/src" },
```

## Running it

This opens KOReader's emulator with pbui loaded. It starts at half a PocketBook's size,
which fits on a desktop; add **--full** for the real screen size, and a book's path to
open it straight away:

```sh
scripts/emulator.sh
scripts/emulator.sh --full ~/Books/some-book.epub
```

## Testing

The tests are in **tests/drive**. Each one drives the emulator like a person would,
tapping, waiting and checking what's on the screen, without opening a window. They run
several at once, each in its own KOReader home, and then the linters run.

While you work on one part, run just its tests by name. Run all of them before you send
a pull request:

```sh
scripts/test.sh search comment
scripts/test.sh
```

A test's log and screenshots land in the **build** folder, which isn't committed.

## Style

StyLua formats the code, and the lint fails on anything it would change. To format
everything:

```sh
stylua main.lua pbui tests/drive scripts/drive.lua
```

Run it twice if the lint still complains: a few calls only settle on the second pass.

The commit that first formatted everything is skipped by `git blame` once you run:

```sh
git config blame.ignoreRevsFile .git-blame-ignore-revs
```

## Trying it on your e-reader

Build the translations first, or pbui shows its menus in English:

```sh
scripts/l10n.sh mo
```

Then connect your e-reader to your computer over USB, as in the
[README's install steps](README.md#installing-it), and copy these from your checkout into
a folder called **pbui.koplugin** in KOReader's plugins folder (on a PocketBook that's
applications/koreader/plugins):

- main.lua, _meta.lua and LICENSE
- the pbui, icons and l10n folders

Leave the rest out: the scripts, tests and build folder aren't part of the plugin. Restart
KOReader afterwards so it loads the new copy.

If KOReader closes or something goes wrong, its log is the file **crash.log** in
KOReader's own folder on the device (applications/koreader on a PocketBook). Attach it to
an issue or pull request when you report a problem.

### With developer mode

Some PocketBooks have a developer mode, which lets your computer log in to the device
over the USB cable with SSH. If yours does, three scripts save you the copying. They
connect to root@192.168.205.1, the address a PocketBook gives itself over USB; set
**PB_HOST** if yours differs.

This copies the plugin to the device, translations included. Restart KOReader afterwards:

```sh
scripts/deploy.sh
```

This saves what's on the screen to the reference/captures folder, which isn't committed.
It needs [ImageMagick](https://imagemagick.org), and the pictures come out grey, even on
a colour screen. For a picture taken in landscape, give the turn needed to stand it
upright:

```sh
scripts/capture.sh reader-menu
scripts/capture.sh landscape-menu 90
```

If the device freezes, run this before you restart it. It saves the kernel's log, which
is lost on restart, along with KOReader's crash.log:

```sh
scripts/oops.sh
```

While the SSH connection is up the device never lets Wi-Fi go idle, so test pbui's Wi-Fi
features unplugged: put the device to sleep and wake it once you've disconnected.

## Translations

When you add or change text the user sees, regenerate the translations' template, or the
lint fails:

```sh
scripts/l10n.sh pot
```

Translating itself is covered in [l10n/TRANSLATING.md](l10n/TRANSLATING.md).

## The other scripts

The rest of the **scripts** folder is for my own work, and you shouldn't need it. It
copies the stock reader's files off a PocketBook to compare against, seeds translations
from the firmware, renders the README's screenshots and publishes releases. If you need
one of these for a change, ask in an issue.
