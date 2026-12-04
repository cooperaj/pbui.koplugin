#!/usr/bin/env python3
"""Renders the README's screenshots as captioned cards, all the same size.

Reads the emulator screenshots in docs/screenshots/raw/ and writes a card for each to
docs/screenshots/. Change a caption here and run it again. Needs Pillow and Noto Sans
(the system's, or the copy in a KOReader checkout: KOREADER_DIR, default ~/Projects/koreader).
"""
import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

CAPTIONS = {
    "reader-menu": "Tap the centre of the screen to open the reader menu, with the page "
                   "slider and quick actions",
    "contents": "Table of contents, alongside bookmarks, notes and book info",
    "notes": "Notes for the book: a highlight with its comment, and a word saved from the "
             "dictionary with its definition and the text around it",
    "book-info": "Book info with cover, details and actions",
    "selection": "Selecting text: note, dictionary, search, highlight colours and the "
                 "large stock drag handles!",
    "dictionary": "Dictionary lookup panel. Save a translation as a note and it appears "
                  "differently in the notes view",
    "note-entry": "Writing a comment in Note mode. Choose highlighter colours and use the "
                  "stock keyboard",
    "note-mode": "Note mode: a marker, comments, an eraser and a camera. Drag out any area "
                 "and save it as a screenshot note",
    "page-layout": "Page settings give line spacing, margins, hyphenation and font size with "
                   "further options for font choice and onscreen elements",
    "settings": "and just because you probably don’t believe it’s KOReader, here’s the "
                "full settings menu, accessed just the same way",
}

PAD = 28            # card edge to screenshot, and around the caption
RADIUS = 18         # card corners
FONT_SIZE = 25
LINE_GAP = 9
LINES = 3           # caption room, so every card is the same height
CARD = (234, 236, 240)       # a soft grey, so the white screens stand out from it
CARD_EDGE = (214, 217, 222)
SHOT_EDGE = (178, 182, 189)
SHADOW = (0, 0, 0, 38)        # under the screen, offset and blurred
SHADOW_OFFSET = 4
SHADOW_BLUR = 8
TEXT = (52, 56, 62)

root = Path(__file__).resolve().parent.parent
raw = root / "docs/screenshots/raw"
out = root / "docs/screenshots"
koreader = Path(os.environ.get("KOREADER_DIR", Path.home() / "Projects/koreader"))


def font():
    for f in ("/usr/share/fonts/noto/NotoSans-Regular.ttf",
              "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
              koreader / "resources/fonts/noto/NotoSans-Regular.ttf"):
        if Path(f).exists():
            return ImageFont.truetype(str(f), FONT_SIZE)
    raise SystemExit("Noto Sans not found")


def wrap(draw, text, face, width):
    lines, line = [], ""
    for word in text.split():
        trial = f"{line} {word}".strip()
        if draw.textlength(trial, font=face) <= width:
            line = trial
        else:
            lines.append(line)
            line = word
    lines.append(line)
    if len(lines) > LINES:
        raise SystemExit(f"caption too long ({len(lines)} lines): {text}")
    return lines


def render(name, caption, face):
    shot = Image.open(raw / f"{name}.png").convert("RGB")
    sw, sh = shot.size
    line_h = FONT_SIZE + LINE_GAP
    w = sw + 2 * PAD
    h = PAD + sh + PAD + LINES * line_h - LINE_GAP + PAD

    # Transparent outside the rounded card, so it sits on light or dark pages
    card = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(card)
    draw.rounded_rectangle((0, 0, w - 1, h - 1), RADIUS, fill=CARD, outline=CARD_EDGE, width=2)
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rectangle(
        (PAD, PAD + SHADOW_OFFSET, PAD + sw, PAD + sh + SHADOW_OFFSET), fill=SHADOW)
    card.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(SHADOW_BLUR)))
    card.paste(shot, (PAD, PAD))
    draw.rectangle((PAD - 1, PAD - 1, PAD + sw, PAD + sh), outline=SHOT_EDGE)

    lines = wrap(draw, caption, face, sw)
    # The caption's lines centred in its room
    y = PAD + sh + PAD + (LINES - len(lines)) * line_h // 2
    for line in lines:
        draw.text((w / 2, y), line, font=face, fill=TEXT, anchor="mt")
        y += line_h
    card.save(out / f"{name}.png", optimize=True)


def main():
    face = font()
    for name, caption in CAPTIONS.items():
        render(name, caption, face)
        print(out / f"{name}.png")


if __name__ == "__main__":
    main()
