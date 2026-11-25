#!/bin/sh
# Copies the firmware's reader and its English strings from the PocketBook, and extracts
# the reader's QML into reference/reader-qml. For reference only; reference/ isn't committed.
set -eu
host=${PB_HOST:-root@192.168.205.1}
here="$(cd "$(dirname "$0")" && pwd)"
ref="$here/../reference"
mkdir -p "$ref/firmware"
ssh -q -o BatchMode=yes "$host" 'cat /ebrmain/cramfs/bin/eink-reader.app' > "$ref/firmware/eink-reader.app"
ssh -q -o BatchMode=yes "$host" 'cat /ebrmain/language/en.txt' > "$ref/firmware/en.txt"
ssh -q -o BatchMode=yes "$host" 'cd /ebrmain/qml/com/pocketbook && tar cf - controls' | tar xf - -C "$ref/firmware"
rm -rf "$ref/reader-qml"
mkdir -p "$ref/reader-qml"
python3 -I "$here/extract-qrc.py" "$ref/firmware/eink-reader.app" "$ref/reader-qml"
