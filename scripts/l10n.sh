#!/usr/bin/env bash
# pbui's translations: l10n/<lang>/pbui.po, KOReader's language codes (de, pt_BR, zh_CN),
# from the template l10n/templates/pbui.pot. Needs GNU gettext.
#
#   scripts/l10n.sh pot          regenerate the template from the code's _(), C_(), N_()
#   scripts/l10n.sh new <lang>   start l10n/<lang>/pbui.po from the template
#   scripts/l10n.sh update       merge the template into every .po
#   scripts/l10n.sh mo           compile every .po (and the tests' fixtures) to pbui.mo
#   scripts/l10n.sh check        fail if the template is out of date (scripts/lint.sh)
#
# The .mo files aren't committed: deploy.sh, test.sh and release.sh compile them. The
# template has no line numbers, so moving code doesn't change it.
set -eu
cd "$(dirname "$0")/.."
pot=l10n/templates/pbui.pot

xgettext_pot() {
    # shellcheck disable=SC2046
    xgettext --from-code=utf-8 --language=Lua \
        --keyword=_ --keyword=C_:1c,2 --keyword=N_:1,2 --keyword=NC_:1c,2,3 \
        --add-comments=@translators --add-location=file \
        --package-name=pbui --msgid-bugs-address=https://github.com/cooperaj/pbui.koplugin/issues \
        _meta.lua main.lua $(find pbui -name '*.lua' | sort) -o "$1"
}

# Without the line that changes on every run
strip_date() { grep -v '^"POT-Creation-Date: ' "$1"; }

case "${1:-}" in
    pot)
        mkdir -p "$(dirname "$pot")"
        xgettext_pot "$pot"
        echo "$pot: $(grep -c '^msgid ' "$pot") strings"
        ;;
    new)
        lang=${2:?usage: $0 new <lang>}
        [ -e "l10n/$lang/pbui.po" ] && { echo "l10n/$lang/pbui.po is already there" >&2; exit 1; }
        mkdir -p "l10n/$lang"
        msginit --no-translator --locale="$lang" -i "$pot" -o "l10n/$lang/pbui.po"
        ;;
    update)
        for po in l10n/*/pbui.po; do
            [ -f "$po" ] || continue
            msgmerge --quiet --update --backup=none --add-location=file "$po" "$pot"
        done
        ;;
    mo)
        for po in l10n/*/pbui.po tests/fixtures/l10n/*/pbui.po; do
            [ -f "$po" ] || continue
            mo=${po%.po}.mo
            [ "$mo" -nt "$po" ] || msgfmt --no-hash -o "$mo" "$po"
        done
        ;;
    check)
        tmp=$(mktemp)
        trap 'rm -f "$tmp"' EXIT
        xgettext_pot "$tmp"
        if ! diff -q <(strip_date "$pot") <(strip_date "$tmp") > /dev/null; then
            echo "l10n: $pot is out of date; run scripts/l10n.sh pot" >&2
            diff <(strip_date "$pot") <(strip_date "$tmp") | head -20 >&2
            exit 1
        fi
        ;;
    *)
        sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
        exit 2
        ;;
esac
