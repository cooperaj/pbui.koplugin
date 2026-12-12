#!/usr/bin/env bash
# Runs tests/drive scripts in the emulator at the captures' size, 1264x1680 (the half-size ones,
# named *-half.lua, at half size), several at once, then lints the plugin. Exits non-zero
# if any fail. KOREADER_DIR as for scripts/drive.sh.
#
#   scripts/test.sh                  every test, then lint
#   scripts/test.sh search comment   just those (names or paths), then lint
#   scripts/test.sh -j 4 ...         at most 4 at once (default 8)
#
# Most of a test's time is spent waiting on KOReader's UI, so they run side by side. Each
# gets its own KOReader home (KO_HOME) under build/home, with a copy of the emulator's
# settings and of the book, so their settings and the book's sidecar don't collide.
set -u
cd "$(dirname "$0")/.."
jobs_max=8
if [ "${1:-}" = "-j" ]; then jobs_max=$2; shift 2; fi

kodir="${KOREADER_DIR:-$HOME/Projects/koreader}"
emulator=$(ls -d "$kodir"/koreader-emulator-*/koreader | head -n 1)
book="$kodir/test/juliet.epub"

tests=()
if [ $# -eq 0 ]; then
    tests=(tests/drive/*.lua)
else
    for a in "$@"; do
        case "$a" in
            *.lua) tests+=("$a") ;;
            *) tests+=("tests/drive/$a.lua") ;;
        esac
    done
fi

# pbui's translations, and the tests' fixture catalogs
scripts/l10n.sh mo || exit 1

results=build/results
rm -rf "$results" && mkdir -p "$results" build/home

run_one() {
    local t=$1 name env home log
    name=$(basename "$t" .lua)
    case "$t" in
        *-half.lua) env="DRIVE_W=632 DRIVE_H=840 DRIVE_DPI=150" ;;
        *) env="" ;;
    esac
    home="$PWD/build/home/$name"
    rm -rf "$home" && mkdir -p "$home"
    cp "$emulator/settings.reader.lua" "$home/" 2>/dev/null
    # Auto warmth off: its schedule sets night mode on waking, which the tests broadcast
    [ -f "$home/settings.reader.lua" ] \
        && sed -i 's/\["autowarmth_activate"\] = [0-9]*/["autowarmth_activate"] = 0/' "$home/settings.reader.lua"
    # And its other settings (gestures, hotkeys...): without them KOReader sets up its
    # defaults, which take taps the tests expect the plugin to have
    [ -d "$emulator/settings" ] && cp -r "$emulator/settings" "$home/"
    cp "$book" "$home/"
    # The book's sidecar from tests/fixtures: opened before, on KOReader's own margins and
    # line spacing (no pbui presets), so each run starts from the same page layout
    cp -r tests/fixtures/juliet.sdr "$home/"
    # As they were before the run, for checksettings.lua to compare with
    before="$PWD/build/home/$name.before"
    rm -rf "$before" && mkdir -p "$before/juliet.sdr"
    cp "$home/settings.reader.lua" "$before/" 2>/dev/null
    cp "$home"/juliet.sdr/*.lua "$before/juliet.sdr/"
    log="build/$name.log"
    env $env KO_HOME="$home" scripts/drive.sh "$t" "$home/$(basename "$book")" > "$log" 2>&1
    local status=$?
    # The settings it left: read back, nothing KOReader would lose, none of the user's gone
    [ -f "$home/settings.reader.lua" ] \
        && { "$emulator/luajit" scripts/checksettings.lua "$home/settings.reader.lua" \
            "$before/settings.reader.lua" >> "$log" 2>&1 || status=1; }
    for f in "$home"/juliet.sdr/*.lua; do
        [ -f "$f" ] || continue
        case "$f" in *.old) continue ;; esac
        "$emulator/luajit" scripts/checksettings.lua "$f" "$before/juliet.sdr/$(basename "$f")" \
            >> "$log" 2>&1 || status=1
    done
    if [ "$status" = 0 ] && ! grep -qE "check failed|LuaSettings: Failed reading" "$log"; then
        echo "ok    $t ($(grep -c 'drive: ok' "$log") checks)" > "$results/$name"
    else
        { echo "FAIL  $t (see $log)"; grep -E "check failed|drive: .*lua:[0-9]+:|LuaSettings: Failed reading" "$log" | head -3; } > "$results/$name"
    fi
}

for t in "${tests[@]}"; do
    [ -f "$t" ] || { echo "FAIL  $t (no such test)" > "$results/$(basename "$t" .lua)"; continue; }
    run_one "$t" &
    while [ "$(jobs -rp | wc -l)" -ge "$jobs_max" ]; do wait -n; done
done
wait

failed=0
for f in "$results"/*; do
    cat "$f"
    grep -q "^FAIL" "$f" && failed=1
done

scripts/lint.sh || failed=1
exit $failed
