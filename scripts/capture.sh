#!/bin/sh
# Saves what the PocketBook's screen shows to reference/captures/<name>.png.
# Needs developer mode (root SSH over USB). /dev/fb0 is 8-bit grey, so captures are grey.
# The framebuffer stays portrait when the device turns, so give landscape captures the
# degrees to turn them upright (90 or 270).
#   scripts/capture.sh reader-menu
#   scripts/capture.sh landscape-menu 90
set -eu
name=${1:?usage: scripts/capture.sh <name> [rotate-degrees]}
rotate=${2:-0}
host=${PB_HOST:-root@192.168.205.1}
out="$(cd "$(dirname "$0")/.." && pwd)/reference/captures"
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

ssh -q -o BatchMode=yes "$host" 'cat /sys/class/graphics/fb0/virtual_size /sys/class/graphics/fb0/modes /sys/class/graphics/fb0/pan' > "$tmp/info"
ssh -q -o BatchMode=yes "$host" 'cat /dev/fb0' > "$tmp/fb"

vw=$(sed -n 1p "$tmp/info" | cut -d, -f1)
vh=$(sed -n 1p "$tmp/info" | cut -d, -f2)
h=$(sed -n 2p "$tmp/info" | sed 's/.*x\([0-9]*\).*/\1/')
yoff=$(sed -n 3p "$tmp/info" | cut -d, -f2)
bpp=$(( $(stat -c %s "$tmp/fb") / (vw * vh) ))
[ "$bpp" = 1 ] || { echo "expected 8-bit grey, got $bpp bytes per pixel" >&2; exit 1; }

magick -size "${vw}x${vh}" -depth 8 "gray:$tmp/fb" -crop "${vw}x${h}+0+${yoff}" +repage -rotate "$rotate" "$out/$name.png"
echo "$out/$name.png"
