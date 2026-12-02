--[[--
The Contents screen's notes tab: the book's highlights and notes, as the firmware's reader
lists them. KOReader's highlights are the firmware's markers; a highlight with a note is
its comment.

Layout from the firmware's notes library (/ebrmain/qml/com/pocketbook/notes:
common/TouchNoteView.qml, custom/DefaultNoteView.qml, common/Comment.qml, LocalValues.qml)
and its reader's tabs/NotesTab.qml, checked against the captures (`contents-notes`,
`contents-notes-expanded`):

- A row: the highlight's colour down its left edge, dp(13) wide (colour screens only);
  then, dp(24) in, ▶ (▼ when open), the kind of note's icon and one line of text, faded
  at its end over dp(44); "→ 7", the page, on the right. A dotted line under it.
  Closed, the line is the highlighted text; open, it's the date, a size smaller, and
  the whole text follows, then the note in a rounded box with a pointer.
- The rows start closed. A tap on a row opens or closes it; a tap on its page goes there.
  EXPAND ALL / COLLAPSE ALL between the page buttons.
- It scrolls with the finger, with a scroll bar and the page buttons.

A dictionary note (saved from the dictionary panel's marker, dictionary.lua) shows as the
firmware's saved translations do (the `stock-translation-notes` capture): the translation
icon and the word; open, each sense saved under the dictionary icon, its part of speech
above it, then after a line the text around the word under the quote icon, wrapping as
any text does, the word inverted where it falls. Only while its note is as it was saved; edited, it's a plain note.

A screenshot note (snapnote.lua; the `snapshot-note-preview` capture, DefaultNoteView.qml)
shows note_screenshot and its date, open or closed; open, "Screenshot", its crop framed
(scaled down to the column and half the list), dp(10), then its comment if it has one. One
without a comment has no colour bar (it's a page bookmark to KOReader).

A long press on a row flashes its pressed frame, then opens the firmware's popup beside it
(`stock-notes-row-menu`), with the firmware's items for its kind (Notes:rowChoices): Add
comment, Edit and Delete comment, Rename screenshot, Delete note (a screenshot's files with
it). Rename quote and Select Multiple are left out (see rowChoices).

The header's filter (NotesFilterPopup.qml, filterpopup.lua): All Notes, Highlights (and,
on colour screens, by colour: All, then KOReader's four), Comments, and Dictionary notes
(the firmware's Translations), each with its count, the chosen one ticked; the header's
icon shows it (empik_filter, filtered_highlights with the colour's spot, filtered_comment,
filtered_translations). It starts at All Notes each time the tab is shown, as the
firmware's (its Reseter). Screenshots (camera, filtered_screenshots) after Comments, as
the firmware's; Pencils are left out: KOReader has none.
Nothing to show: the firmware's message for the filter, under its icon.

The header's sort (NotesComplexSortReceipt.qml), kept between books: by page 1-99 or 99-1,
newest or oldest first, or by chapter: by page, under a heading for each chapter (the shared
controls' SectionHeader: listElementHeight, Heading5 grey in capitals, centred a little
low, its start faded when cut short, a line under it, dp(15) in).

The header's text size (NotesFontSizeSettingsPanel.qml, the `stock-notes-textsize`
capture): Contents' size panel over the header and tabs, its slider one of five sizes
(Notes.TEXT_SIZES), the list following it; ✓ keeps it, × goes back.

Not yet: the saved senses' own ▶ (each opens and closes on the firmware's).
]]

local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local Device = require("device")
local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local _ = require("gettext")
local Screen = Device.screen

local Annotations = require("pbui/annotations")
local Choice = require("pbui/choice")
local DictNote = require("pbui/dictnote")
local DragScroll = require("pbui/dragscroll")
local FilterPopup = require("pbui/filterpopup")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local InputBar = require("pbui/inputbar")
local NoteDialogs = require("pbui/notedialogs")
local Overlay = require("pbui/overlay")
local NoteKinds = require("pbui/notekinds")
local ScrollList = require("pbui/scrolllist")
local SnapNote = require("pbui/snapnote")
local Theme = require("pbui/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local MAIN_PT = 8      -- GlobalValues.defaultFontSize: the page, whatever the text size
local FADE = 44        -- appHeaderFadeSize, in dp

local Notes = ScrollList.into({})
Notes.__index = Notes

-- The header's text size (NotesFontSizeSettingsPanel.qml): five sizes, in points from its
-- design pixels (x 72 / 300), for the text and for the line of an open row. The firmware's
-- first is its default. Kept between books, as its SynchronizedSettings are.
Notes.TEXT_SIZE_SETTING = "pbui_notes_text_size"
Notes.TEXT_SIZES = {
    { main = 7.2, header = 6.24 },
    { main = 7.68, header = 6.72 },
    { main = 8.16, header = 7.2 },
    { main = 9.6, header = 8.64 },
    { main = 11.04, header = 9.6 },
}

function Notes:new(o)
    o = setmetatable(o, self)
    o.open = {}
    return o
end

-- The notes ------------------------------------------------------------------------------

-- What the filter shows: "all", "highlight", "comment" or "dict"; for highlights, a colour
-- or nil for all of them
Notes.SORT_SETTING = "pbui_notes_sort"
Notes.SORTS = {
    { "page_asc", _("By page: 1-99") },
    { "page_desc", _("By page: 99-1") },
    { "newest", _("Newest first") },
    { "oldest", _("Oldest first") },
    { "chapter", _("By chapter") },
}

function Notes.sortMode()
    return G_reader_settings:readSetting(Notes.SORT_SETTING) or "page_asc"
end

local function group(row)
    return row.kind.group
end

function Notes:matches(row)
    local f = self.filter or "all"
    if f == "all" then return true end
    if group(row) ~= f then return false end
    return not (f == "highlight" and self.filter_color) or row.item.color == self.filter_color
end

function Notes:collectRows()
    local ui = self.ui
    local all = {}
    if ui.annotation and ui.bookmark then
        for i, item in ipairs(ui.annotation.annotations or {}) do
            -- Its kind (notekinds.lua), as its margin icon tells it: page bookmarks have none
            local kind = NoteKinds.of(item)
            if kind and kind.in_list ~= false then
                local pageno = item.pageno or (ui.rolling and ui.document:getPageFromXPointer(item.page) or item.page)
                local dict = kind.id == "translation" and item.pbui_dict or nil
                table.insert(all, { item = item, kind = kind, pageno = pageno, dict = dict, index = i,
                                    snap = item.pbui_snapshot })
            end
        end
    end
    local counts = { all = #all, highlight = 0, comment = 0, screenshot = 0, dict = 0, colors = {} }
    for _i, row in ipairs(all) do
        local g = group(row)
        counts[g] = counts[g] + 1
        if g == "highlight" and row.item.color then
            counts.colors[row.item.color] = (counts.colors[row.item.color] or 0) + 1
        end
    end
    self.counts, self.total = counts, #all
    local rows = {}
    for _i, row in ipairs(all) do
        if self:matches(row) then table.insert(rows, row) end
    end
    local mode = Notes.sortMode()
    local function byPage(a, b)
        if (a.pageno or 0) ~= (b.pageno or 0) then return (a.pageno or 0) < (b.pageno or 0) end
        return a.index < b.index
    end
    local cmp = byPage
    if mode == "page_desc" then
        cmp = function(a, b) return byPage(b, a) end
    elseif mode == "newest" or mode == "oldest" then
        cmp = function(a, b)
            local da, db = a.item.datetime or "", b.item.datetime or ""
            if da == db then return byPage(a, b) end
            if mode == "newest" then return da > db end
            return da < db
        end
    end
    table.sort(rows, cmp)
    -- By chapter: a heading before each chapter's notes
    if mode == "chapter" then
        local with = {}
        local last
        for _i, row in ipairs(rows) do
            local chapter = row.item.chapter or ""
            if chapter ~= last then
                table.insert(with, { header = chapter })
                last = chapter
            end
            table.insert(with, row)
        end
        rows = with
    end
    self.rows = rows
end

--- Called when the tab is shown: the filter starts at All Notes, as the firmware's
function Notes:onShown()
    self.filter, self.filter_color = "all", nil
end

-- "November 25, 2026, 11:57", from KOReader's "2026-11-25 11:57:03"
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August",
    "September", "October", "November", "December" }
local function noteDate(datetime)
    local y, m, d, hh, mm = (datetime or ""):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+)")
    if not y then return datetime or "" end
    return string.format("%s %d, %s, %s:%s", _(MONTHS[tonumber(m)]), tonumber(d), y, hh, mm)
end

function Notes:free()
    for _, row in ipairs(self.rows or {}) do
        if row.text_box then row.text_box:free() end
        if row.note_box then row.note_box:free() end
        for _, b in ipairs(row.sense_boxes or {}) do b:free() end
        if row.context_bb then row.context_bb:free() end
        if row.snap_bb then row.snap_bb:free() end
        if row.snap_label then row.snap_label:free() end
        row.text_box, row.note_box, row.sense_boxes, row.context_bb = nil, nil, nil, nil
        row.snap_bb, row.snap_label = nil, nil
    end
end

function Notes:metrics()
    local w = self.body.w
    local col_x = dp(24)
    local col_r = w - dp(24) - fd(26)
    local arrow = Icons.widget("desktop_arrow_right")
    local arrow_w = arrow and arrow:getSize().w or dp(25)
    local icon = Icons.widget("note_highlight")
    local icon_w = icon and icon:getSize().w or dp(34)
    local type_x = col_x + arrow_w + fd(12)
    return {
        col_x = col_x, col_r = col_r, arrow_x = col_x, arrow_w = arrow_w,
        type_x = type_x, icon_w = icon_w, text_x = type_x + icon_w,
        header_h = dp(54) + Theme.line,
    }
end

-- An open dictionary note: its senses' column, a level in from the row's
function Notes:dictColumns()
    local metrics = self.m
    local icon_x = metrics.type_x + (metrics.type_x - metrics.arrow_x)
    return icon_x, icon_x + metrics.icon_w + fd(28)
end

function Notes:dictHeight(row)
    local metrics = self.m
    local _, text_x = self:dictColumns()
    local w = metrics.col_r - text_x
    local h = metrics.header_h
    if not row.sense_boxes then
        row.sense_boxes = {}
        for _, s in ipairs(row.dict.senses or {}) do
            local text = s.pos and (s.pos .. "\n" .. s.text) or s.text
            table.insert(row.sense_boxes, TextBoxWidget:new{ text = text, face = Theme.facePoints(self:mainPt()), width = w })
        end
    end
    for _, b in ipairs(row.sense_boxes) do
        h = h + b:getSize().h + 2 * dp(10)
    end
    if row.dict.context then
        if not row.context_bb then row.context_bb = self:renderContext(row.dict.context, w) end
        h = h + Theme.line + row.context_bb:getHeight() + 2 * dp(10)
    end
    return h
end

-- The text around the word, wrapped, into a buffer of its own with the word inverted (not
-- on the screen's: draw.lua, "Two device pitfalls", 2)
function Notes:renderContext(c, w)
    local util = require("util")
    -- Spaced as saved now, for notes saved before
    c = DictNote.context(c.before, c.word, c.after)
    local before, word = c.before, c.word
    local tb = TextBoxWidget:new{ text = before .. word .. c.after, face = Theme.facePoints(self:mainPt()), width = w }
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
        if y2 ~= y1 or x2 <= x1 then x2 = x1 + Draw.textWidth(word_chars[i - first + 1] or "", tb.face) end
        bb:invertRect(x1, y1, math.max(0, math.min(w, x2) - x1), lh)
    end
    tb:free()
    return bb
end

-- A row's height: the header, and when it's open, the text and the note
function Notes:rowHeight(row)
    if row.header then return dp(56) end -- listElementHeight
    local metrics = self.m
    local h = metrics.header_h
    if not self.open[row.item] then return h end
    if row.dict then return self:dictHeight(row) end
    local w = metrics.col_r - metrics.type_x
    if not row.text_box then
        -- A screenshot's: "Screenshot", then its crop and dp(10) (DefaultNoteView.qml)
        local text = row.snap and SnapNote.title(row.item) or row.item.text or ""
        row.text_box = TextBoxWidget:new{ text = text, face = Theme.facePoints(self:mainPt()), width = w }
    end
    if row.snap then
        if not row.snap_bb then row.snap_bb = self:snapImage(row, w) end
        if row.snap_bb then h = h + dp(5.5) + row.snap_bb:getHeight() + 1 + dp(10) end
    end
    h = h + row.text_box:getSize().h
    if row.item.note and row.item.note ~= "" then
        if not row.note_box then
            row.note_box = TextBoxWidget:new{
                text = row.item.note, face = Theme.facePoints(self:mainPt()), width = w - 2 * fd(22.5),
            }
        end
        -- dp(5.5) between, the pointer above the box, dp(10) + dp(12) around the text
        local pointer = Icons.widget("note_comment_pointer")
        h = h + dp(5.5) + (pointer and pointer:getSize().h or 0) + row.note_box:getSize().h + dp(22)
    end
    return h + dp(5.5) * 2
end

-- A screenshot's crop for its open row: at its size, scaled down to fit the column and
-- half the list's height
function Notes:snapImage(row, w)
    local path = SnapNote.cropPath(row.item)
    local image = path and RenderImage:renderImageFile(path)
    if not image then return end
    local iw, ih = image:getWidth(), image:getHeight()
    local scale = math.min(1, (w - 1) / iw, (self.body.h / 2) / ih)
    if scale < 1 then
        image = RenderImage:scaleBlitBuffer(image, math.max(1, math.floor(iw * scale)), math.max(1, math.floor(ih * scale)), true)
    end
    return image
end

function Notes:layout(body)
    self.body = body
    self:free()
    self:collectRows()
    self.m = self:metrics()
    self:measure()
    if not self.scroll then
        self.scroll = DragScroll:new{
            area = function() return self.body end,
            height = function() return self.content_h end,
            redraw = function(mode) self.screen:redraw(self.body, mode) end,
        }
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
end

function Notes:measure()
    local y = 0
    for _, row in ipairs(self.rows) do
        row.y = y
        row.h = self:rowHeight(row)
        y = y + row.h
    end
    -- Room after the last row for the page buttons, as the firmware's list has
    self.content_h = y + fd(105)
end

--- After a row opens or closes, or all do: measured again, the list where it was.
function Notes:refresh()
    self:measure()
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
    self.screen:redraw(self.body)
end

-- Fades out the end of a line over FADE: lighter column by column, to white
local function fadeEnd(bb, x, y, w, h)
    local f = math.min(dp(FADE), w)
    Draw.fadeColumns(bb, x + w - f, y, f, h, true)
end

-- The firmware colours the notes' bars on colour screens only; elsewhere they're the background
local function inColour()
    return Device:hasColorScreen() and Screen.isColorEnabled and Screen:isColorEnabled()
end

-- A note's colour, or nil
function Notes:barColor(row)
    -- A screenshot without a comment is no highlight: no colour
    if not row.item.drawer then return end
    return self.ui.highlight and self.ui.highlight:getHighlightColor(row.item.color)
end

-- Whether a note shows a colour bar, for dithered refreshes (Contents:layout), as Book
-- info's cover: the colour PocketBooks' saturation boost, as the firmware's colours
function Notes:hasPicture()
    if not inColour() then return false end
    for _, row in ipairs(self.rows or {}) do
        if row.item and (self:barColor(row) or row.snap) then return true end
    end
    return false
end

function Notes:paintBar(bb, row, x, y, h)
    if not inColour() then return end
    local color = self:barColor(row)
    if not color then return end
    if Blitbuffer.isColor8(color) then
        Draw.fill(bb, x, y, dp(13), h, color)
    else
        bb:paintRectRGB32(x, y, dp(13), h, Screen.night_mode and color:invert() or color)
    end
end

-- A chapter's heading (the shared controls' SectionHeader)
function Notes:paintHeading(bb, row, ry)
    local b = self.body
    local side = dp(15)
    Draw.fill(bb, b.x, ry, b.w, row.h, Theme.WHITE)
    local face = Theme.facePoints(8.16) -- Heading5
    local text = (row.header ~= "" and row.header or _("Without a chapter")):upper()
    local t = TextWidget:new{ text = text, face = face, fgcolor = Theme.GREY }
    local size = t:getSize()
    local w = b.w - 2 * side
    local ty = ry + math.floor((row.h - size.h) / 2) + fd(10)
    if size.w <= w then
        t:paintTo(bb, b.x + side + math.floor((w - size.w) / 2), ty)
    else
        -- Cut short at its start, which fades in
        t:paintTo(bb, b.x + side + w - size.w, ty)
        Draw.fill(bb, b.x, ry, side, row.h - 1, Theme.WHITE)
        Draw.fadeColumns(bb, b.x + side, ry, math.min(dp(FADE), w), row.h - 1, false)
    end
    t:free()
    Draw.fill(bb, b.x + side, ry + row.h - 1, w, 1, Theme.BLACK)
end

function Notes:paintRow(bb, row, ry)
    if row.header then return self:paintHeading(bb, row, ry) end
    local metrics, b = self.m, self.body
    local x0 = b.x
    local open = self.open[row.item]
    Draw.fill(bb, x0, ry, b.w, row.h, Theme.WHITE)
    self:paintBar(bb, row, x0, ry, row.h)

    local hh = metrics.header_h - Theme.line
    local arrow = open and "desktop_arrow_down_joystick" or "desktop_arrow_right"
    if self.pressed and self.pressed.row == row and self.pressed.part == "arrow" then
        Draw.iconInverted(bb, arrow, Geom:new{ x = x0 + metrics.arrow_x, y = ry, w = metrics.arrow_w, h = hh })
    else
        Draw.icon(bb, arrow, Geom:new{ x = x0 + metrics.arrow_x, y = ry, w = metrics.arrow_w, h = hh })
    end
    Draw.icon(bb, row.kind.list_icon,
        Geom:new{ x = x0 + metrics.type_x, y = ry, w = metrics.icon_w, h = hh })

    -- The page on the right, bold while pressed
    local page_pressed = self.pressed and self.pressed.row == row and self.pressed.part == "page"
    local page = row.pageno and ("→ " .. row.pageno) or "→"
    local face = Theme.facePoints(MAIN_PT, page_pressed)
    local pw = math.max(fd(80), Draw.textWidth(page, face))
    row.page_rect = Geom:new{ x = x0 + metrics.col_r - pw, y = ry, w = pw, h = hh }

    -- The line: the text closed, the date open, faded at its end
    local tx = x0 + metrics.text_x
    local tw = row.page_rect.x - fd(22.5) - tx
    -- A screenshot's line is its name closed, its date open (the `snapshot-note-preview` and
    -- `notes-snapshot-row-menu` captures)
    local line
    if open and not row.dict then
        line = noteDate(row.item.datetime)
    elseif row.snap then
        line = SnapNote.title(row.item)
    else
        line = (row.item.text or ""):gsub("%s+", " ")
    end
    local sizes = Notes.TEXT_SIZES[self:textSize()]
    local lface = Theme.facePoints(open and sizes.header or sizes.main)
    local t = TextWidget:new{ text = line, face = lface }
    local size = t:getSize()
    -- Clipped to its space rather than cut short with "…": the end fades out
    t:paintTo(bb, tx, ry + math.floor((hh - size.h) / 2))
    t:free()
    -- Cut off where its space ends (it may have run on to the screen's edge)
    Draw.fill(bb, tx + tw, ry, x0 + self.body.w - tx - tw, hh, Theme.WHITE)
    if size.w > tw then fadeEnd(bb, tx, ry, tw, hh) end
    -- The page after the line, which may have run under it
    Draw.text(bb, page, face, row.page_rect, "right")

    if open and row.dict then
        self:paintDict(bb, row, ry)
    elseif open then
        local y = ry + metrics.header_h
        row.text_box:paintTo(bb, x0 + metrics.type_x, y)
        y = y + row.text_box:getSize().h
        -- A screenshot's crop, framed
        if row.snap_bb then
            y = y + dp(5.5)
            local iw, ih = row.snap_bb:getWidth(), row.snap_bb:getHeight()
            Draw.blitFrom(bb, row.snap_bb, x0 + metrics.type_x, y, 0, 0, iw, ih)
            bb:paintBorder(x0 + metrics.type_x, y, iw + 1, ih + 1, 1, Theme.BLACK)
            y = y + ih + 1 + dp(10)
        end
        if row.note_box then
            local pointer = Icons.widget("note_comment_pointer")
            local ph = pointer and pointer:getSize().h or 0
            y = y + dp(5.5) + ph
            local box = Geom:new{ x = x0 + metrics.type_x, y = y, w = metrics.col_r - metrics.type_x, h = row.note_box:getSize().h + dp(22) }
            -- Rounded unless it starts above the screen: the C corners take unsigned
            -- coordinates (and it's under the header there anyway)
            bb:paintBorder(box.x, box.y, box.w, box.h, Theme.line, Theme.BLACK, box.y >= 0 and math.floor(ph / 2) or 0)
            if pointer then pointer:paintTo(bb, box.x + dp(16), box.y - ph + Theme.line) end
            row.note_box:paintTo(bb, box.x + fd(22.5), box.y + dp(10))
        end
    end

    -- The dotted line along the bottom of the row's column
    Draw.dottedLine(bb, x0 + metrics.col_x, ry + row.h - Theme.line, metrics.col_r - metrics.col_x, Theme.BLACK)
    if self.pressed and self.pressed.row == row and self.pressed.part == "row" then
        -- defaultPressedFrameBorderWidth: 3 pixels. The same side margin both
        -- sides (TouchNoteView.qml): only the column stops pixelsFromDesign(26) short
        bb:paintBorder(x0 + metrics.col_x, ry, self.body.w - 2 * metrics.col_x, row.h, 3, Theme.BLACK)
    end
end

-- An open dictionary note's senses and the text around the word
function Notes:paintDict(bb, row, ry)
    local metrics, b = self.m, self.body
    local x0 = b.x
    local icon_x, text_x = self:dictColumns()
    local y = ry + metrics.header_h
    for _, box in ipairs(row.sense_boxes) do
        y = y + dp(10)
        Draw.icon(bb, "note_dictionary", Geom:new{ x = x0 + icon_x, y = y, w = metrics.icon_w, h = metrics.icon_w })
        box:paintTo(bb, x0 + text_x, y)
        y = y + box:getSize().h + dp(10)
    end
    local c = row.dict.context
    if not c then return end
    Draw.fill(bb, x0 + metrics.type_x - dp(5), y, metrics.col_r - metrics.type_x + dp(5), Theme.line, Theme.BLACK)
    y = y + Theme.line + dp(10)
    Draw.icon(bb, "note_context_quote", Geom:new{ x = x0 + icon_x, y = y, w = metrics.icon_w, h = metrics.icon_w })
    local cb = row.context_bb
    Draw.blitFrom(bb, cb, x0 + text_x, y, 0, 0, cb:getWidth(), cb:getHeight())
end

function Notes:paintEmpty(bb)
    local parts = { { _("There are no notes yet."), true },
        { _("Please, long tap on a text in a book to quickly create a note."), false } }
    local icon
    if (self.total or 0) > 0 then
        -- Some notes, none the filter shows: its message, under its icon
        local f = Notes.FILTERS[self.filter or "all"]
        parts = { { f.empty, true } }
        icon = Icons.widget(f.icon)
    end
    local top = ScrollList.paintEmpty(self, bb, parts)
    if icon then
        local b, size = self.body, icon:getSize()
        icon:paintTo(bb, b.x + math.floor((b.w - size.w) / 2), top - size.h - dp(10))
    end
end

function Notes:anyClosed()
    for _, row in ipairs(self.rows) do
        if row.item and not self.open[row.item] then return true end
    end
    return false
end

function Notes:buttonText()
    if #self.rows == 0 then return nil end
    return self:anyClosed() and _("Expand all") or _("Collapse all")
end

-- The first row reaching below y (in the content's coordinates): rows run down in order
function Notes:firstRowBelow(y)
    local rows = self.rows
    local lo, hi = 1, #rows + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if rows[mid].y + rows[mid].h > y then hi = mid else lo = mid + 1 end
    end
    return lo
end

-- The row under pos and its rect on the screen, if any
function Notes:rowAt(pos)
    local row = self.rows[self:firstRowBelow(pos.y - self.body.y + self.scroll.offset)]
    if not row then return nil end
    local r = Geom:new{ x = self.body.x, y = self.body.y - self.scroll.offset + row.y, w = self.body.w, h = row.h }
    if pos:intersectWith(r) then return row, r end
end

function Notes:paintTo(bb)
    local b = self.body
    Draw.fill(bb, b.x, b.y, b.w, b.h, Theme.WHITE)
    if #self.rows == 0 then
        self:paintEmpty(bb)
        return
    end
    -- Only the rows in sight
    local off = self.scroll.offset
    for i = self:firstRowBelow(off), #self.rows do
        local row = self.rows[i]
        if row.y >= off + b.h then break end
        self:paintRow(bb, row, b.y - off + row.y)
    end
    self:paintPager(bb, self.content_h)
    self:paintButton(bb)
end

--- The control under pos (Overlay.control), if any: Expand all / Collapse all, a page
--- button, a note's page (going to it), or the note (opening or closing it); the note's
--- on the tap only.
function Notes:controlAt(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return nil end
    local c = self:buttonAt(pos, function()
        local open = self:anyClosed()
        for _, row in ipairs(self.rows) do
            if row.item then self.open[row.item] = open or nil end
        end
        self:refresh()
    end) or self:pagerAt(pos)
    if c then return c end
    local row, r = self:rowAt(pos)
    if not row or row.header then return nil end
    if row.page_rect and pos:intersectWith(row.page_rect) and pos.y < r.y + self.m.header_h then
        return Overlay.tapOnly(Overlay.control(self, "pressed", { row = row, part = "page" }, row.page_rect,
            function() self:goTo(row) end))
    end
    local part = pos.x < self.body.x + self.m.type_x and pos.y < r.y + self.m.header_h and "arrow" or "row"
    return Overlay.tapOnly(Overlay.control(self, "pressed", { row = row, part = part }, r, function()
        self.open[row.item] = not self.open[row.item] or nil
        self:refresh()
    end))
end

-- The header's buttons -------------------------------------------------------------------

-- The filter's choices: title, icon in the list, icon in the header, message when empty
Notes.FILTERS = {
    all = { title = _("All Notes"), icon = "note", header = "empik_filter" },
    highlight = { title = _("Highlights"), icon = "marker_tr", header = "filtered_highlights",
        empty = _("There are no highlights in this book yet.") },
    comment = { title = _("Comments"), icon = "synopsis_notes_comment", header = "filtered_comment",
        empty = _("There are no comments in this book yet.") },
    screenshot = { title = _("Screenshots"), icon = "camera", header = "filtered_screenshots",
        empty = _("There are no screenshots in this book yet.") },
    dict = { title = _("Dictionary notes"), icon = "translation", header = "filtered_translations",
        empty = _("There are no dictionary notes in this book yet.") },
}
local FILTER_ORDER = { "all", "highlight", "comment", "screenshot", "dict" }

function Notes:colorOf(name)
    local hl = self.ui.highlight
    return hl and hl:getHighlightColor(name, nil, true) or Theme.BLACK
end

local COLOR_NAMES = { blue = _("Blue"), purple = _("Purple"), yellow = _("Yellow"), green = _("Green") }

-- The text size ---------------------------------------------------------------------------

--- The text size's step, 1 to 5: one being tried in the header's panel, else the kept one.
function Notes:textSize()
    if self.trying_size then return self.trying_size end
    local i = G_reader_settings:readSetting(Notes.TEXT_SIZE_SETTING) or 1
    return math.max(1, math.min(#Notes.TEXT_SIZES, i))
end

function Notes:mainPt()
    return Notes.TEXT_SIZES[self:textSize()].main
end

--- Shows the list at a step (the panel's slider), the list where it was. keep: kept as the
--- text size from now on (the panel's ✓); nil step: back to the kept one (its ×).
function Notes:setTextSize(step, keep)
    if keep then
        G_reader_settings:saveSetting(Notes.TEXT_SIZE_SETTING, step)
        self.trying_size = nil
    else
        self.trying_size = step
    end
    self:free() -- the rows' text, made again at the size
    if self.body then self:refresh() end
end

--- The header's buttons: filter, sort, text size
function Notes:headerButtons()
    local f = Notes.FILTERS[self.filter or "all"]
    return {
        { id = "filter", icon = f.header, inverted = self.popup_open == "filter",
          badge = self.filter == "highlight" and self.filter_color and self:colorOf(self.filter_color) or nil },
        { id = "sort", icon = "bookstore_change_sort_order", inverted = self.popup_open == "sort" },
        { id = "font", icon = "font_size" },
    }
end

function Notes:setFilter(filter, color)
    self.filter, self.filter_color = filter, color
    self.scroll.offset = 0
    self:layout(self.body)
    self.screen:redraw()
end

-- The filter popup's choices, each calling closed() before it filters; highlights by
-- colour in a sublist on colour screens
function Notes:filterChoices(closed)
    local choices = {}
    local counts = self.counts or { colors = {} }
    for _i, key in ipairs(FILTER_ORDER) do
        local f = Notes.FILTERS[key]
        local c = { text = f.title, icon = f.icon, count = counts[key] or 0,
                    checked = (self.filter or "all") == key }
        if key == "all" then c.count = self.total or 0 end
        if key == "highlight" then
            if self.filter == "highlight" and self.filter_color then c.badge = self:colorOf(self.filter_color) end
            c.callback = function() closed(); self:setFilter("highlight", nil) end
            if Device:hasColorScreen() then
                -- By colour: all of them, then each
                local swatches = {}
                for _j, name in ipairs(Annotations.COLORS) do table.insert(swatches, self:colorOf(name)) end
                local sub = { { text = _("All"), swatches = swatches, count = counts.highlight,
                                checked = self.filter == "highlight" and not self.filter_color,
                                callback = function() closed(); self:setFilter("highlight", nil) end } }
                for _j, name in ipairs(Annotations.COLORS) do
                    table.insert(sub, { text = COLOR_NAMES[name], swatches = { self:colorOf(name) },
                        count = counts.colors[name] or 0,
                        checked = self.filter == "highlight" and self.filter_color == name,
                        callback = function() closed(); self:setFilter("highlight", name) end })
                end
                c.sublist = sub
            end
        else
            c.callback = function() closed(); self:setFilter(key, nil) end
        end
        table.insert(choices, c)
    end
    return choices
end

function Notes:onHeaderButton(id, rect)
    if id ~= "filter" and id ~= "sort" then return end
    local function closed()
        self.popup_open = nil
        self.screen:redraw(rect)
    end
    self.popup_open = id
    self.screen:redraw(rect)
    if id == "filter" then
        FilterPopup:new{ header = _("Filter by"), choices = self:filterChoices(closed), below = rect, on_cancel = closed }:show()
    else
        local choices = {}
        local mode = Notes.sortMode()
        for _i, sort in ipairs(Notes.SORTS) do
            table.insert(choices, { text = sort[2], checked = sort[1] == mode, callback = function()
                closed()
                G_reader_settings:saveSetting(Notes.SORT_SETTING, sort[1])
                self.scroll.offset = 0
                self:layout(self.body)
                self.screen:redraw()
            end })
        end
        FilterPopup:new{ choices = choices, plain = true, below = rect, on_cancel = closed }:show()
    end
end

-- A long press on a row: the firmware's popup beside it, with Delete note
function Notes:onHold(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return end
    local row, r = self:rowAt(pos)
    if not row or row.header then return end
    -- Kept on the screen: a row taller than the list points at its part in sight
    local top = math.max(r.y, self.body.y)
    local bottom = math.min(r.y + r.h, self.body.y + self.body.h)
    -- The row's pressed frame flashes first, as on a tap (the firmware's)
    self.screen:pressControl(Overlay.control(self, "pressed", { row = row, part = "row" }, r, function()
        self.screen:redraw(r)
        local choices, actions = self:rowChoices(row)
        Choice:new{
            row = Geom:new{ x = r.x, y = top, w = r.w, h = bottom - top },
            choices = choices,
            on_choose = function(i) actions[i]() end,
        }:show()
    end))
end

-- A row's long-press choices, then Delete note:
-- - a highlight's: Add comment (the `notes-highlight-row-menu` capture); a comment's: Edit
--   comment, Delete comment (as a screenshot's with one). The firmware's Rename quote is
--   left out (user, 2026-12-02): it lets the quote say anything, with no way to see the
--   highlighted text short of its page;
-- - a screenshot's: Add comment and Rename screenshot without a comment
--   (`notes-snapshot-row-menu`), Rename screenshot, Edit and Delete comment with one
--   (`notes-snapshot-comment-row-menu`).
-- - a dictionary note's: its margin icon's items (notekinds.lua: Edit saved translation,
--   Edit context, Delete context; the `notes-dict-row-menu` capture). Its Edit translated
--   word is left out as Rename quote is: the word is the highlighted text.
-- Their Select Multiple is left out: KOReader has nothing it could act on.
function Notes:rowChoices(row)
    local choices, actions = {}, {}
    local function add(text, icon, action)
        table.insert(choices, { text = text, icon = icon })
        table.insert(actions, action)
    end
    local id = row.kind and row.kind.id
    if id == "highlight" or id == "comment" then
        local item = row.item
        local hl = self.ui.highlight
        local function edit() NoteDialogs.editComment(hl, item, function() self:reload() end) end
        if id == "highlight" then
            add(_("Add comment"), "comment", edit)
        else
            add(_("Edit comment"), "edit_comment", edit)
            add(_("Delete comment"), "reader_delete_comment", function()
                Annotations.setNote(hl, item, nil)
                self:reload()
            end)
        end
    end
    if id == "translation" and row.kind.menu then
        local item = row.item
        local hl = self.ui.highlight
        local args = { on_done = function() self:reload() end }
        for _i, entry in ipairs(row.kind.menu(item)) do
            add(entry.text, entry.icon, function()
                entry.action(hl, item, args)
                -- What's done at once (Delete context) shows at once; a dialog's on save
                self:reload()
            end)
        end
    end
    if row.snap then
        local item = row.item
        local hl = self.ui.highlight
        local function edit() NoteDialogs.snapshotComment(hl, item, function() self:reload() end) end
        if item.note and item.note:match("%S") then
            add(_("Rename screenshot"), "rename", function() self:rename(row) end)
            add(_("Edit comment"), "edit_comment", edit)
            add(_("Delete comment"), "reader_delete_comment", function()
                SnapNote.removeComment(self.ui, item)
                self:reload()
            end)
        else
            if SnapNote.canComment(item) then add(_("Add comment"), "comment", edit) end
            add(_("Rename screenshot"), "rename", function() self:rename(row) end)
        end
    end
    add(_("Delete note"), "trash", function() self:delete(row) end)
    return choices, actions
end

-- The list made again from the book's notes, and redrawn
function Notes:reload()
    self:layout(self.body)
    self.screen:redraw(self.body)
end

-- Rename screenshot: the firmware's input bar with the name, all selected
function Notes:rename(row)
    local item = row.item
    InputBar:new{
        text = SnapNote.title(item),
        bold = true,
        select_all = true,
        on_enter = function(text)
            SnapNote.rename(self.ui, item, text)
            self:reload()
        end,
    }:show()
end

function Notes:delete(row)
    -- A kind's own delete first (a screenshot's takes its files with it)
    if row.kind and row.kind.delete then
        row.kind.delete(self.ui.highlight, row.item)
    else
        Annotations.delete(self.ui.highlight, row.item)
    end
    self.open[row.item] = nil
    self:layout(self.body)
    self.screen:redraw(self.body)
end

function Notes:goTo(row)
    local ui = self.ui
    self.screen:onClose()
    if ui.link then ui.link:addCurrentLocationToStack() end
    -- No marker_xp: KOReader's marker (a black box at the line, a second) isn't the
    -- firmware's
    ui.bookmark:gotoBookmark(row.item.page)
end


return Notes
