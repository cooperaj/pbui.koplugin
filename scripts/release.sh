#!/bin/sh
# Tags main and publishes a GitHub release with pbui.koplugin.zip attached.
#
#   scripts/release.sh 1.0.0 notes.md     tag, build, push the tag, publish the release
#   scripts/release.sh 1.0.0 --build      tag (locally) and build build/pbui.koplugin.zip only
#
# The notes file is the release's description; without one GitHub writes it from the
# commits. The zip is built from the tag with git archive, so it holds exactly what was
# tagged: the same files deploy.sh copies to the device (keep the two lists alike), and the
# translations, l10n/<lang>/pbui.mo, compiled from the tag's .po files.
set -eu
cd "$(dirname "$0")/.."

usage() { echo "usage: $0 <version> [notes.md | --build]" >&2; exit 2; }
[ $# -ge 1 ] && [ $# -le 2 ] || usage
version=$1
notes=${2:-}
zip=build/pbui.koplugin.zip
case $notes in
    ''|--build) ;;
    *) [ -f "$notes" ] || { echo "No notes file at $notes" >&2; exit 1; } ;;
esac

if git rev-parse -q --verify "refs/tags/$version" >/dev/null; then
    echo "Using the existing tag $version ($(git rev-parse --short "$version^{}"))"
else
    [ "$(git branch --show-current)" = main ] || { echo "Not on main." >&2; exit 1; }
    [ -z "$(git status --porcelain)" ] || { echo "The working tree isn't clean." >&2; exit 1; }
    git fetch -q origin main
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] \
        || { echo "main isn't the same as origin/main; push or pull first." >&2; exit 1; }
    git tag -a "$version" -m "$version"
    echo "Tagged $version at $(git rev-parse --short HEAD)"
fi

mkdir -p build
rm -f "$zip"
git archive --format=zip --prefix=pbui.koplugin/ -o "$zip" "$version" \
    _meta.lua main.lua LICENSE pbui icons
stage=build/release-l10n
rm -rf "$stage"
for po in $(git ls-tree -r --name-only "$version" -- l10n | grep '/pbui\.po$'); do
    mkdir -p "$stage/$(dirname "$po")"
    git show "$version:$po" | msgfmt --no-hash -o "$stage/${po%.po}.mo" -
done
if [ -d "$stage/l10n" ]; then
    python3 - "$zip" "$stage" <<'EOF'
import os, sys, zipfile
zip_path, stage = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(zip_path, "a", zipfile.ZIP_DEFLATED) as z:
    for root, _dirs, files in os.walk(os.path.join(stage, "l10n")):
        for f in sorted(files):
            path = os.path.join(root, f)
            z.write(path, "pbui.koplugin/" + os.path.relpath(path, stage))
EOF
fi
echo "Built $zip ($(wc -c <"$zip") bytes)"

[ "$notes" = --build ] && exit 0
if [ -n "$notes" ]; then
    set -- --notes-file "$notes"
else
    set -- --generate-notes
fi

git push origin "refs/tags/$version"
gh release create "$version" "$zip" --verify-tag --title "$version" "$@"
