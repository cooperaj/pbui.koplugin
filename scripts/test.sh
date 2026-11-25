#!/bin/sh
# Runs every tests/drive script in the emulator at the Era Color's size, then the
# half-size ones (named *-half.lua) at half size, and lints the plugin. Exits non-zero if
# any fail. KOREADER_DIR as for scripts/drive.sh.
set -u
cd "$(dirname "$0")/.."
failed=0
for t in tests/drive/*.lua; do
    case "$t" in
        *-half.lua) env="DRIVE_W=632 DRIVE_H=840 DRIVE_DPI=150" ;;
        *) env="" ;;
    esac
    log="build/$(basename "$t" .lua).log"
    if env $env scripts/drive.sh "$t" > "$log" 2>&1 && ! grep -q "check failed" "$log"; then
        echo "ok    $t ($(grep -c 'drive: ok' "$log") checks)"
    else
        echo "FAIL  $t (see $log)"
        grep -E "check failed|drive: .*lua:[0-9]+:" "$log" | head -3
        failed=1
    fi
done
if command -v luacheck > /dev/null; then
    luacheck --config "${KOREADER_DIR:-$HOME/Projects/koreader}/.luacheckrc" -q main.lua pbui scripts/drive.lua tests || failed=1
fi
exit $failed
