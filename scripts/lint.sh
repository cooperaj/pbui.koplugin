#!/usr/bin/env bash
# Lints the plugin with StyLua, luacheck and selene, all three even if one fails, and
# lint-names.py (a module's field and function sharing a name), and checks that the
# translations' template is up to date (scripts/l10n.sh check), and greps for
# require("gettext") outside the l10n wrapper and for _("..."):upper(). Exits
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

# Modules take _ from pbui/base/l10n; only the wrapper and the boot stub's fallback may
# require KOReader's gettext directly.
if grep -rnE 'require\(?\s*["'\'']gettext["'\'']' main.lua _meta.lua pbui \
    --include='*.lua' | grep -vE '^pbui/(base/l10n|device/firstpaint)\.lua:' >&2; then
    echo 'lint: take _ from require("pbui/base/l10n"), not require("gettext")' >&2
    failed=1
fi

# Capitals of a translated string need Utf8Proc.uppercase_dumb; :upper() skips non-ASCII.
if grep -rnE '_\("[^"]*"\):upper\(\)' main.lua _meta.lua pbui --include='*.lua' >&2; then
    echo 'lint: use Utf8Proc.uppercase_dumb(_("...")), not _("..."):upper()' >&2
    failed=1
fi

exit $failed
