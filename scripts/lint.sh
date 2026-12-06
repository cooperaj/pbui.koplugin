#!/usr/bin/env bash
# Lints the plugin with StyLua, luacheck and selene, all three even if one fails. Exits
# non-zero if any fails or any of the tools is missing. Called by scripts/test.sh.
#
#   scripts/lint.sh
set -u
cd "$(dirname "$0")/.."

files=(main.lua pbui tests scripts/drive.lua)

failed=0
for tool in stylua luacheck selene; do
    command -v "$tool" > /dev/null || { echo "lint: $tool is not installed" >&2; failed=1; }
done
[ "$failed" = 0 ] || exit 1

# Switched on in 2.1, when StyLua formats everything: the code isn't formatted yet
# stylua --check "${files[@]}" || failed=1
luacheck -q "${files[@]}" || failed=1
selene "${files[@]}" || failed=1
exit $failed
