#!/bin/sh
# Runs a scripts/drive.lua script in KOReader's emulator, at the captures' size (1264x1680) and with
# no window, and saves its screenshots to build/shots. See drive.lua for the script's API.
# DRIVE_W, DRIVE_H and DRIVE_DPI change the screen (e.g. 632, 840, 150 for half size).
#   scripts/drive.sh tests/drive/menu.lua [book]
# KOREADER_DIR is the KOReader source tree with a built emulator (default
# ~/Projects/koreader). The book defaults to one of KOReader's test books.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
script="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
kodir="${KOREADER_DIR:-$HOME/Projects/koreader}"
book="${2:-$kodir/test/juliet.epub}"
shots="$here/../build/shots"
mkdir -p "$shots"
shots="$(cd "$shots" && pwd)"
emulator=$(ls -d "$kodir"/koreader-emulator-*/koreader | head -n 1)
cd "$emulator"
SDL_VIDEODRIVER=dummy EMULATE_READER_W=${DRIVE_W:-1264} EMULATE_READER_H=${DRIVE_H:-1680} EMULATE_READER_DPI=${DRIVE_DPI:-300} \
    timeout 120 ./luajit "$here/drive.lua" "$script" "$book" "$shots"
