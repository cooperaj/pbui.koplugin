--[[--
The notes tab's rows, by layout (notes.lua keeps the list: its rows, filter, sizes, header
and actions). A note's kind (notekinds.lua) says which layout its row has, as `row`:

- text (highlights and comments; the `contents-notes-expanded` capture): closed, the
  highlighted text on one line; open, its date on that line, then the whole text, then the
  comment, if any, in a rounded box with a pointer (common/Comment.qml);
- screenshot (snapnote.lua; the `snapshot-note-preview` and `notes-snapshot-row-menu`
  captures, DefaultNoteView.qml): closed, its name ("Screenshot" until renamed); open, its
  date, then its name, its crop framed (scaled down to the column and half the list),
  dp(10), then its comment as a text row's;
- dict (a dictionary note, dictnote.lua; the `stock-translation-notes` capture): closed,
  the word; open, still the word, then each sense saved under the dictionary icon, its part
  of speech above it, then after a line the text around the word under the quote icon,
  wrapping as any text does, the word inverted where it falls.

A layout has line(row), the text on the row's line, and dated, true for the note's date
there instead while the row is open; height(list, row), the row's
height open (the line's included); paint(list, bb, row, x, y), what's under the line, the
row at (x, y); free(row), what it made for the row; and picture, true if the row shows an
image (the list's dithered refreshes, Notes:hasPicture). `list` is the Notes list: its
metrics (list.m), text size (list:mainPt()) and body.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local RenderImage = require("ui/renderimage")
local TextBoxWidget = require("ui/widget/textboxwidget")
local util = require("util")
local Screen = Device.screen

local Annotations = require("pbui/notes/annotations")
local DictNote = require("pbui/dict/dictnote")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local SnapNote = require("pbui/snap/snapnote")
local Theme = require("pbui/base/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local NoteRows = {}

local function freeAll(row, keys)
    for _index, k in ipairs(keys) do
        if row[k] then row[k]:free() end
        row[k] = nil
    end
end

-- Text -------------------------------------------------------------------------------------

local Text = { picture = false }
NoteRows.text = Text

-- What the open row's text is: the highlighted text
function Text.title(row)
    return row.item.text or ""
end

function Text.line(row)
    local line = (row.item.text or ""):gsub("%s+", " ")
    return line
end
-- Its date on the line when open
Text.dated = true

-- The picture between the text and the comment, its height with the space around it; none
-- for text
function Text.pictureHeight()
    return 0
end
function Text.paintPicture(_list, _bb, _row, _x0, y)
    return y
end

function Text.height(list, row)
    local m = list.m
    local w = m.col_r - m.type_x
    local h = m.header_h
    local layout = row.layout
    if not row.text_box then
        row.text_box = TextBoxWidget:new {
            text = layout.title(row),
            face = Theme.facePoints(list:mainPt()),
            width = w,
        }
    end
    h = h + layout.pictureHeight(list, row, w)
    h = h + row.text_box:getSize().h
    if Annotations.hasComment(row.item) then
        if not row.note_box then
            row.note_box = TextBoxWidget:new {
                text = row.item.note,
                face = Theme.facePoints(list:mainPt()),
                width = w - 2 * fd(22.5),
            }
        end
        -- dp(5.5) between, the pointer above the box, dp(10) + dp(12) around the text
        local pointer = Icons.widget("note_comment_pointer")
        h = h + dp(5.5) + (pointer and pointer:getSize().h or 0) + row.note_box:getSize().h + dp(22)
    end
    return h + dp(5.5) * 2
end

function Text.paint(list, bb, row, x0, ry)
    local m = list.m
    local y = ry + m.header_h
    row.text_box:paintTo(bb, x0 + m.type_x, y)
    y = y + row.text_box:getSize().h
    y = row.layout.paintPicture(list, bb, row, x0, y)
    if row.note_box then
        local pointer = Icons.widget("note_comment_pointer")
        local ph = pointer and pointer:getSize().h or 0
        y = y + dp(5.5) + ph
        local box = Geom:new {
            x = x0 + m.type_x,
            y = y,
            w = m.col_r - m.type_x,
            h = row.note_box:getSize().h + dp(22),
        }
        -- Rounded unless it starts above the screen: the C corners take unsigned
        -- coordinates (and it's under the header there anyway)
        bb:paintBorder(
            box.x,
            box.y,
            box.w,
            box.h,
            Theme.line,
            Theme.BLACK,
            box.y >= 0 and math.floor(ph / 2) or 0
        )
        if pointer then pointer:paintTo(bb, box.x + dp(16), box.y - ph + Theme.line) end
        row.note_box:paintTo(bb, box.x + fd(22.5), box.y + dp(10))
    end
end

function Text.free(row)
    freeAll(row, { "text_box", "note_box" })
end

-- Screenshot -------------------------------------------------------------------------------

local Screenshot = setmetatable({ picture = true }, { __index = Text })
NoteRows.screenshot = Screenshot

function Screenshot.title(row)
    return SnapNote.title(row.item)
end

function Screenshot.line(row)
    return SnapNote.title(row.item)
end

-- Its crop: at its size, scaled down to fit the column and half the list's height
local function crop(list, row, w)
    local path = SnapNote.cropPath(row.item)
    local image = path and RenderImage:renderImageFile(path)
    if not image then return end
    local iw, ih = image:getWidth(), image:getHeight()
    local scale = math.min(1, (w - 1) / iw, (list.body.h / 2) / ih)
    if scale < 1 then
        image = RenderImage:scaleBlitBuffer(
            image,
            math.max(1, math.floor(iw * scale)),
            math.max(1, math.floor(ih * scale)),
            true
        )
    end
    return image
end

function Screenshot.pictureHeight(list, row, w)
    if not row.snap_bb then row.snap_bb = crop(list, row, w) end
    if not row.snap_bb then return 0 end
    return dp(5.5) + row.snap_bb:getHeight() + 1 + dp(10)
end

-- The crop, framed
function Screenshot.paintPicture(list, bb, row, x0, y)
    local image = row.snap_bb
    if not image then return y end
    local x = x0 + list.m.type_x
    y = y + dp(5.5)
    local iw, ih = image:getWidth(), image:getHeight()
    Draw.blitFrom(bb, image, x, y, 0, 0, iw, ih)
    bb:paintBorder(x, y, iw + 1, ih + 1, 1, Theme.BLACK)
    return y + ih + 1 + dp(10)
end

function Screenshot.free(row)
    freeAll(row, { "text_box", "note_box", "snap_bb" })
end

-- Dictionary note ------------------------------------------------------------------------

local Dict = { picture = false }
NoteRows.dict = Dict

-- The word, open or closed
Dict.line = Text.line
Dict.dated = false

-- Its senses' column, a level in from the row's
local function dictColumns(m)
    local icon_x = m.type_x + (m.type_x - m.arrow_x)
    return icon_x, icon_x + m.icon_w + fd(28)
end

-- The text around the word, wrapped, into a buffer of its own with the word inverted (not
-- on the screen's: draw.lua, "Two device pitfalls", 2)
local function renderContext(list, c, w)
    -- Spaced as saved now, for notes saved before
    c = DictNote.context(c.before, c.word, c.after)
    local before, word = c.before, c.word
    local tb = TextBoxWidget:new {
        text = before .. word .. c.after,
        face = Theme.facePoints(list:mainPt()),
        width = w,
    }
    local h = tb:getSize().h
    local bb = Draw.buffer(w, h, Screen.bb)
    bb:fill(Blitbuffer.COLOR_WHITE)
    tb:paintTo(bb, 0, 0)
    local word_chars = util.splitToChars(word)
    local first = #util.splitToChars(before) + 1
    local last = first + #word_chars -- the character after it
    local lh = tb.line_height_px
    -- Character by character, so a word broken over two lines is inverted on both
    for i = first, last - 1 do
        local x1, y1 = tb:_getXYForCharPos(i)
        local x2, y2 = tb:_getXYForCharPos(i + 1)
        if y2 ~= y1 or x2 <= x1 then
            x2 = x1 + Draw.textWidth(word_chars[i - first + 1] or "", tb.face)
        end
        bb:invertRect(x1, y1, math.max(0, math.min(w, x2) - x1), lh)
    end
    tb:free()
    return bb
end

function Dict.height(list, row)
    local m = list.m
    local d = row.item.pbui_dict
    local _type_x, text_x = dictColumns(m)
    local w = m.col_r - text_x
    local h = m.header_h
    if not row.sense_boxes then
        row.sense_boxes = {}
        for _index, s in ipairs(d.senses or {}) do
            local text = s.pos and (s.pos .. "\n" .. s.text) or s.text
            table.insert(
                row.sense_boxes,
                TextBoxWidget:new { text = text, face = Theme.facePoints(list:mainPt()), width = w }
            )
        end
    end
    for _index, b in ipairs(row.sense_boxes) do
        h = h + b:getSize().h + 2 * dp(10)
    end
    if d.context then
        if not row.context_bb then row.context_bb = renderContext(list, d.context, w) end
        h = h + Theme.line + row.context_bb:getHeight() + 2 * dp(10)
    end
    return h
end

function Dict.paint(list, bb, row, x0, ry)
    local m = list.m
    local icon_x, text_x = dictColumns(m)
    local y = ry + m.header_h
    for _index, box in ipairs(row.sense_boxes) do
        y = y + dp(10)
        Draw.icon(
            bb,
            "note_dictionary",
            Geom:new { x = x0 + icon_x, y = y, w = m.icon_w, h = m.icon_w }
        )
        box:paintTo(bb, x0 + text_x, y)
        y = y + box:getSize().h + dp(10)
    end
    local cb = row.context_bb
    if not cb then return end
    Draw.fill(bb, x0 + m.type_x - dp(5), y, m.col_r - m.type_x + dp(5), Theme.line, Theme.BLACK)
    y = y + Theme.line + dp(10)
    Draw.icon(
        bb,
        "note_context_quote",
        Geom:new { x = x0 + icon_x, y = y, w = m.icon_w, h = m.icon_w }
    )
    Draw.blitFrom(bb, cb, x0 + text_x, y, 0, 0, cb:getWidth(), cb:getHeight())
end

function Dict.free(row)
    for _index, b in ipairs(row.sense_boxes or {}) do
        b:free()
    end
    row.sense_boxes = nil
    freeAll(row, { "context_bb" })
end

--- The layout of a kind's rows
function NoteRows.of(kind)
    return NoteRows[kind.row or "text"]
end

return NoteRows
