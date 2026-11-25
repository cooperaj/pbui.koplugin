#!/bin/sh
# Runs KOReader's emulator at the Era Color's size, loading this plugin from its checkout
# (the folder above it is in KOReader's extra_plugin_paths). KOREADER_DIR is the KOReader
# source tree with a built emulator.
set -eu
cd "${KOREADER_DIR:-$HOME/Projects/koreader}"
exec ./kodev run -W 1264 -H 1680 -D 300 "$@"
