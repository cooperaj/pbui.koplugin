#!/usr/bin/env python3
"""Seeds pbui's translations from the PocketBook firmware's own language files.

For each language given (KOReader's codes: de, pt_BR, zh_CN), every string in the
template that's still untranslated in l10n/<lang>/pbui.po is looked up by its English
text in the firmware's en.txt. The
firmware's text for that key in the language becomes the translation, with a
"# firmware: @Key" comment. Short strings (up to --max-words words) go in as they
are; longer ones are marked fuzzy, so msgfmt leaves them out until someone checks
them (the text is PocketBook's). Strings that already have a translation are left
alone, so hand edits survive a re-run. Plural strings aren't seeded. When the English
matches several keys that translate differently, the keys the stock QML uses
(qsTr("@Key") in reference/, extracted from the firmware, or in --reference) decide; if they don't, the
string is reported as ambiguous and left out; --key settles it by hand. Strings KOReader
translates are seeded too: pbui's catalog comes first (pbui/base/l10n.lua), so pbui
reads as the stock reader does; read each batch for the firmware's own mistakes.

    scripts/l10n-seed.py --firmware <dir> de fr          seed those languages
    scripts/l10n-seed.py --firmware <dir> --all          every language the firmware and KOReader have
    scripts/l10n-seed.py --firmware <dir> de --only Settings Rotate   just those strings
    scripts/l10n-seed.py ... --key May=@May              use that key for that string
    scripts/l10n-seed.py ... --dry-run                   report, change nothing

<dir> is the firmware's language folder: /ebrmain/language copied off the device, or
pbemu's ebrmain/language. KOReader's catalogs, $KOREADER_DIR/l10n (default
~/Projects/koreader), tell --all which languages KOReader has. A new language's .po is
started by scripts/l10n.sh new, which takes its plural rule from KOReader's catalog.
Needs GNU gettext (msgcat, msginit, msgmerge). Run
scripts/l10n.sh pot first if the code's strings have changed.
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
POT = os.path.join(ROOT, "l10n", "templates", "pbui.pot")

# KOReader's language code → the firmware's file, where it isn't the code without
# its region. The firmware's gr is Georgian and its am Armenian.
FIRMWARE_FILE = {
    "zh_CN": "ch",
    "zh_TW": "zh",
    "zh": "zh",
    "nb_NO": "no",
    "ka": "gr",
    "hy": "am",
}
# And back, for --all: the firmware's file → KOReader's codes (its l10n folders)
KOREADER_CODES = {
    "ch": ["zh_CN"],
    "zh": ["zh_TW"],
    "no": ["nb_NO"],
    "gr": ["ka"],
    "am": ["hy"],
    "pt": ["pt_PT", "pt_BR"],
    "it": ["it_IT"],
    "nl": ["nl_NL"],
    "pl": ["pl"],
    "bg": ["bg_BG"],
    "lt": ["lt_LT"],
}


def firmware_file(lang):
    return FIRMWARE_FILE.get(lang, lang.split("_")[0])


def qml_keys(references):
    """The keys the stock QML translates: qsTr("@Key") or qsTr('@Key') in every .qml
    under the folders given."""
    keys = set()
    for root, _dirs, files in (w for ref in references for w in os.walk(ref)):
        for name in files:
            if name.endswith(".qml"):
                with open(os.path.join(root, name), encoding="utf-8", errors="replace") as f:
                    keys.update(re.findall(r"""qsTr\(["'](@[A-Za-z0-9_\-]+)["']""", f.read()))
    return keys


def koreader_po(l10n, lang):
    """KOReader's catalog for a language, or the language without its region; None."""
    for code in (lang, lang.split("_")[0]):
        path = os.path.join(l10n, code, "koreader.po")
        if os.path.exists(path):
            return path
    return None


def read_firmware(path):
    """A firmware language file as {key: text}: "@Key=Text" lines after the language's
    name; a line without "@" carries on the one before it."""
    entries = {}
    key = None
    with open(path, encoding="utf-8") as f:
        lines = f.read().split("\n")
    for line in lines[1:]:
        if line.startswith("@") and "=" in line:
            key, text = line.split("=", 1)
            entries[key] = text
        elif key is not None and line:
            entries[key] += "\n" + line
    return {k: v.replace("\\n", "\n") for k, v in entries.items()}


def unquote(s):
    s = s.strip()
    assert s.startswith('"') and s.endswith('"'), s
    out, i, s = [], 0, s[1:-1]
    escapes = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            out.append(escapes.get(s[i + 1], s[i + 1]))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t") + '"'


def read_po(path):
    """A .po or .pot's messages, through msgcat (so the format is gettext's own), as
    dicts with ctxt, id, plural, strs (a list) and fuzzy. Obsolete ones are left out."""
    text = subprocess.run(
        ["msgcat", "--no-wrap", "--no-location", path], capture_output=True, text=True, check=True
    ).stdout
    messages, cur, field = [], None, None

    def finish():
        if cur and cur.get("id") is not None:
            messages.append(cur)

    for line in text.split("\n") + [""]:
        if line.startswith("#~"):
            continue
        if not line.strip():
            finish()
            cur, field = None, None
            continue
        if cur is None:
            cur = {"ctxt": None, "id": None, "plural": None, "strs": [], "fuzzy": False}
        if line.startswith("#,"):
            cur["fuzzy"] = "fuzzy" in line
        elif line.startswith("#"):
            continue
        elif line.startswith("msgctxt "):
            cur["ctxt"], field = unquote(line[8:]), "ctxt"
        elif line.startswith("msgid_plural "):
            cur["plural"], field = unquote(line[13:]), "plural"
        elif line.startswith("msgid "):
            cur["id"], field = unquote(line[6:]), "id"
        elif line.startswith("msgstr"):
            cur["strs"].append(unquote(line.split(" ", 1)[1]))
            field = "strs"
        elif line.startswith('"'):
            if field == "strs":
                cur["strs"][-1] += unquote(line)
            else:
                cur[field] += unquote(line)
    return [m for m in messages if m["id"] != ""]


def seed(lang, args, by_english, stock_keys):
    fw_path = os.path.join(args.firmware, firmware_file(lang) + ".txt")
    if not os.path.exists(fw_path):
        print(f"{lang}: no firmware file ({os.path.basename(fw_path)}), skipped")
        return
    fw = read_firmware(fw_path)

    if not koreader_po(args.koreader, lang):
        print(f"{lang}: KOReader has no catalog for it, so no one can choose it")

    po = os.path.join(ROOT, "l10n", lang, "pbui.po")
    done = set()
    if os.path.exists(po):
        done = {(m["ctxt"], m["id"]) for m in read_po(po) if any(m["strs"])}

    seeded, ambiguous, unmatched, missing = [], [], [], []
    for m in read_po(POT):
        key = (m["ctxt"], m["id"])
        if args.only and m["id"] not in args.only:
            continue
        if m["plural"] is not None or key in done:
            continue
        keys = [args.key[m["id"]]] if m["id"] in args.key else by_english.get(m["id"], [])
        if not keys:
            unmatched.append(m["id"])
            continue
        # The stock reader's keys first, so the comment names the one it uses
        keys = sorted((k for k in keys if k in fw), key=lambda k: k not in stock_keys)
        texts = sorted({fw[k] for k in keys})
        if len(texts) > 1:
            # The ones the stock reader uses decide
            stock = [k for k in keys if k in stock_keys]
            if len({fw[k] for k in stock}) == 1:
                keys, texts = stock, [fw[stock[0]]]
        if not texts:
            missing.append(m["id"])
        elif len(texts) > 1:
            ambiguous.append((m["id"], keys))
        else:
            source = keys[0]
            fuzzy = len(m["id"].split()) > args.max_words
            seeded.append((m, source, texts[0], fuzzy))

    print(
        f"{lang}: {sum(not s[3] for s in seeded)} seeded, {sum(s[3] for s in seeded)} fuzzy, "
        f"{len(ambiguous)} ambiguous, {len(missing)} not in {os.path.basename(fw_path)}, "
        f"{len(unmatched)} with no firmware match"
    )
    for m, source, text, fuzzy in seeded:
        print(f"    {m['id']!r} -> {text!r} ({source}{', fuzzy' if fuzzy else ''})")
    for msgid, keys in ambiguous:
        print(f"    ambiguous: {msgid!r} ({', '.join(keys)})")
    for msgid in missing:
        print(f"    not in {os.path.basename(fw_path)}: {msgid!r}")
    for msgid in unmatched:
        print(f"    no firmware match: {msgid!r}")
    if args.dry_run or not seeded:
        return

    if not os.path.exists(po):
        os.makedirs(os.path.dirname(po), exist_ok=True)
        subprocess.run([os.path.join(ROOT, "scripts", "l10n.sh"), "new", lang], check=True, capture_output=True)
    with tempfile.TemporaryDirectory() as tmp:
        compendium = os.path.join(tmp, "seed.po")
        with open(compendium, "w", encoding="utf-8") as f:
            f.write('msgid ""\nmsgstr ""\n"Content-Type: text/plain; charset=UTF-8\\n"\n\n')
            for m, source, text, fuzzy in seeded:
                f.write(f"# firmware: {source}\n")
                if fuzzy:
                    f.write("#, fuzzy\n")
                if m["ctxt"] is not None:
                    f.write(f"msgctxt {quote(m['ctxt'])}\n")
                f.write(f"msgid {quote(m['id'])}\nmsgstr {quote(text)}\n\n")
        subprocess.run(
            [
                "msgmerge", "--quiet", "--update", "--backup=none", "--no-fuzzy-matching",
                "--add-location=file", "--compendium", compendium, po, POT,
            ],
            check=True,
        )
    print(f"    wrote {os.path.relpath(po, ROOT)}")


def main():
    parser = argparse.ArgumentParser(
        description=__doc__.split("\n\n")[0], formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("langs", nargs="*", help="KOReader language codes")
    parser.add_argument("--firmware", required=True, help="the firmware's language folder")
    parser.add_argument(
        "--koreader",
        default=os.path.join(os.environ.get("KOREADER_DIR", os.path.expanduser("~/Projects/koreader")), "l10n"),
        help="KOReader's l10n folder",
    )
    parser.add_argument("--all", action="store_true", help="every language the firmware and KOReader have")
    parser.add_argument("--only", nargs="+", metavar="MSGID", help="just these strings (their English)")
    parser.add_argument("--max-words", type=int, default=4, help="longer strings are marked fuzzy (4)")
    parser.add_argument(
        "--reference",
        nargs="+",
        default=[os.path.join(ROOT, "reference")],
        help="folders of the firmware's QML, to settle ambiguous matches (reference/); for"
        " the notes and book info views add the firmware's qml/com/pocketbook",
    )
    parser.add_argument(
        "--key",
        nargs="+",
        default=[],
        metavar="MSGID=@KEY",
        help="the firmware key to use for a string, where several match",
    )
    parser.add_argument("--dry-run", action="store_true", help="report, change nothing")
    args = parser.parse_args()

    keys = {}
    for pair in args.key:
        msgid, sep, key = pair.rpartition("=")
        if not sep or not key.startswith("@"):
            parser.error(f"--key {pair}: not MSGID=@KEY")
        keys[msgid] = key
    args.key = keys

    en = read_firmware(os.path.join(args.firmware, "en.txt"))
    by_english = {}
    for key, text in en.items():
        by_english.setdefault(text, []).append(key)

    stock_keys = qml_keys([r for r in args.reference if os.path.isdir(r)])
    if not stock_keys:
        print(f"No stock QML in {args.reference}: ambiguous matches stay ambiguous")

    langs = list(args.langs)
    if args.all:
        for name in sorted(os.listdir(args.firmware)):
            code, ext = os.path.splitext(name)
            if ext == ".txt" and code != "en":
                # Only languages KOReader has: no one could choose the others
                langs += [c for c in KOREADER_CODES.get(code, [code]) if koreader_po(args.koreader, c)]
    if not langs:
        parser.error("no languages: name some, or --all")
    for lang in langs:
        seed(lang, args, by_english, stock_keys)


if __name__ == "__main__":
    sys.exit(main())
