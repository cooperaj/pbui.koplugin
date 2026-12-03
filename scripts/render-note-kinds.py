#!/usr/bin/env python3
"""Renders docs/note-kinds.json, the note kinds against every place they offer something,
as a table in docs/images/note-kinds.svg. Change the JSON (and notekinds.lua, which
tests/drive/notekinds.lua checks it against), then run this again.
"""
import json
import textwrap
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "docs" / "note-kinds.json"
OUT = ROOT / "docs" / "images" / "note-kinds.svg"

FONT = "Noto Sans, DejaVu Sans, Helvetica, Arial, sans-serif"
SIZE = 13
LINE = 18
PAD = 10
PLACE_W = 210
KIND_W = 225
WRAP = 30  # characters per line in a kind's column
HEAD_H = 56
INK, GREY, RULE, SHADE = "#111", "#777", "#bbb", "#f2f2f2"


def wrapped(text, width=WRAP):
    return textwrap.wrap(text, width) or [""]


def cell_lines(cell):
    """A cell's lines, each (text, style): items, then what's left out, or why it's empty."""
    lines = []
    for item in cell.get("items", []):
        for i, part in enumerate(wrapped(item, WRAP - 2)):
            lines.append((("• " if i == 0 else "  ") + part, "item"))
    for item in cell.get("left_out", []):
        for i, part in enumerate(wrapped(item, WRAP - 2)):
            lines.append((("– " if i == 0 else "  ") + part, "out"))
    if not lines:
        note = cell.get("none", "")
        lines = [(part, "none") for part in wrapped(note)] if note else [("—", "none")]
    return lines


def text(x, y, s, style="item", anchor="start"):
    attrs = {
        "item": f'fill="{INK}"',
        "head": f'fill="{INK}" font-weight="bold"',
        "out": f'fill="{GREY}" text-decoration="line-through"',
        "none": f'fill="{GREY}" font-style="italic"',
        "sub": f'fill="{GREY}" font-size="{SIZE - 2}"',
    }[style]
    return f'<text x="{x}" y="{y}" text-anchor="{anchor}" {attrs}>{escape(s)}</text>'


def main():
    doc = json.loads(SRC.read_text())
    kinds, places = doc["kinds"], doc["places"]
    width = PLACE_W + KIND_W * len(kinds)
    out = []
    y = PAD + 22
    out.append(text(PAD, y, doc["title"], "head"))
    y += PAD
    # The kinds across the top
    top = y
    out.append(f'<rect x="0" y="{top}" width="{width}" height="{HEAD_H}" fill="{SHADE}"/>')
    for i, k in enumerate(kinds):
        x = PLACE_W + i * KIND_W + PAD
        out.append(text(x, top + 24, k["label"], "head"))
        out.append(text(x, top + 42, k["sub"], "sub"))
    y = top + HEAD_H
    # A row per place
    for n, p in enumerate(places):
        cols = [cell_lines(doc["cells"][k["id"]].get(p["id"], {})) for k in kinds]
        label = wrapped(p["label"] + (" ✓" if p.get("checked") else ""), 26)
        module = wrapped(p["module"], 30)
        h = max(len(label) + len(module), max(len(c) for c in cols)) * LINE + 2 * PAD
        if n % 2:
            out.append(f'<rect x="0" y="{y}" width="{width}" height="{h}" fill="{SHADE}"/>')
        out.append(f'<line x1="0" y1="{y}" x2="{width}" y2="{y}" stroke="{RULE}"/>')
        ty = y + PAD + SIZE
        for part in label:
            out.append(text(PAD, ty, part, "head"))
            ty += LINE
        for part in module:
            out.append(text(PAD, ty, part, "sub"))
            ty += LINE
        for i, lines in enumerate(cols):
            x = PLACE_W + i * KIND_W + PAD
            ty = y + PAD + SIZE
            for s, style in lines:
                out.append(text(x, ty, s, style))
                ty += LINE
        y += h
    out.append(f'<line x1="0" y1="{y}" x2="{width}" y2="{y}" stroke="{RULE}"/>')
    for i in range(len(kinds) + 1):
        x = PLACE_W + i * KIND_W - (1 if i == len(kinds) else 0)
        out.append(f'<line x1="{x}" y1="{top}" x2="{x}" y2="{y}" stroke="{RULE}"/>')
    # The legend and the notes
    y += PAD + SIZE
    for mark, meaning in doc["legend"]:
        out.append(text(PAD, y, f"{mark}  {meaning}", "sub"))
        y += LINE
    out.append(text(PAD, y, "–  struck through: left out (see the mark)", "sub"))
    y += LINE
    for note in doc["notes"]:
        out.append(text(PAD, y, note, "sub"))
        y += LINE
    height = y + PAD
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
           f'viewBox="0 0 {width} {height}" font-family="{FONT}" font-size="{SIZE}">\n'
           f'<rect width="100%" height="100%" fill="#fff"/>\n' + "\n".join(out) + "\n</svg>\n")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(svg)
    print(OUT)


if __name__ == "__main__":
    main()
