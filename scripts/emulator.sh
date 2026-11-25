#!/bin/sh
# Runs KOReader's emulator with this plugin loaded from its checkout (the folder above it
# is in KOReader's extra_plugin_paths). Any other arguments go to KOReader, such as a book.
#   scripts/emulator.sh [--full] [book]
# By default the screen is an Era Color at half size (632x840, 150 dpi), which fits on a
# desktop; everything draws at half scale. --full is the Era Color's own 1264x1680 at
# 300 dpi, the size scripts/drive.sh uses to compare with the device's captures.
# KOREADER_DIR is the KOReader source tree with a built emulator.
set -eu
size="-W 632 -H 840 -D 150"
if [ "${1:-}" = "--full" ]; then
    size="-W 1264 -H 1680 -D 300"
    shift
fi
cd "${KOREADER_DIR:-$HOME/Projects/koreader}"
# shellcheck disable=SC2086
exec ./kodev run $size "$@"
