#!/usr/bin/env bash
# Lints the plugin with StyLua, luacheck and selene, all three even if one fails, and
# lint-names.py (a module's field and function sharing a name), and checks that the
# translations' template is up to date (scripts/l10n.sh check). Exits
# non-zero if any fails or any of the tools is missing. Called by scripts/test.sh.
#
#   scripts/lint.sh
set -u
cd "$(dirname "$0")/.."

files=(main.lua pbui tests/drive scripts/drive.lua scripts/settingscheck.lua scripts/checksettings.lua)

failed=0
for tool in stylua luacheck selene; do
    command -v "$tool" > /dev/null || { echo "lint: $tool is not installed" >&2; failed=1; }
done
[ "$failed" = 0 ] || exit 1

stylua --check "${files[@]}" || failed=1
luacheck -q "${files[@]}" || failed=1
selene "${files[@]}" || failed=1
scripts/lint-names.py main.lua pbui || failed=1
scripts/l10n.sh check || failed=1
exit $failed
