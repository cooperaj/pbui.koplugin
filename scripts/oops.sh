#!/bin/sh
# Saves the device's kernel log and KOReader's crash.log to reference/captures/oops-<time>/,
# for a freeze: the kernel log is lost when the device restarts, so run this before.
# A display driver crash shows there as "Internal error: Oops" with "eink_" in its trace.
set -eu
host=${PB_HOST:-root@192.168.205.1}
out="$(cd "$(dirname "$0")/.." && pwd)/reference/captures/oops-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
ssh -q -o BatchMode=yes -o ConnectTimeout=8 "$host" 'dmesg' > "$out/dmesg.txt"
ssh -q -o BatchMode=yes -o ConnectTimeout=8 "$host" 'ps' > "$out/ps.txt"
ssh -q -o BatchMode=yes -o ConnectTimeout=8 "$host" 'cat /mnt/ext1/applications/koreader/crash.log' > "$out/crash.log"
grep -E "Internal error|Comm:|LR is at|\(eink_|\(disp_" "$out/dmesg.txt" || echo "No kernel oops in the log"
echo "$out"
