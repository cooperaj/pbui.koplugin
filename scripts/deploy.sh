#!/bin/sh
# Copies the plugin into KOReader on the PocketBook over SSH (developer mode). Restart
# KOReader afterwards. To remove it, delete the folder it prints.
set -eu
host=${PB_HOST:-root@192.168.205.1}
dest=${PB_KOREADER:-/mnt/ext1/applications/koreader}/plugins/pbui.koplugin
cd "$(dirname "$0")/.."
tar cf - _meta.lua main.lua LICENSE pbui icons | ssh -q -o BatchMode=yes "$host" "rm -rf '$dest' && mkdir -p '$dest' && tar xf - -C '$dest'"
echo "$host:$dest"
