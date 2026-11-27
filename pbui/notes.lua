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

A long press on a row flashes its pressed frame, then opens the firmware's popup beside it
(`stock-notes-row-menu`), with only Delete note: its Add comment, Rename quote and Select Multiple have nothing to act on
in KOReader's annotations.

The header's filter (NotesFilterPopup.qml, filterpopup.lua): All Notes, Highlights (and,
on colour screens, by colour: All, then KOReader's four), Comments, and Dictionary notes
(the firmware's Translations), each with its count, the chosen one ticked; the header's
icon shows it (empik_filter, filtered_highlights with the colour's spot, filtered_comment,
filtered_translations). It starts at All Notes each time the tab is shown, as the
firmware's (its Reseter). Screenshots and Pencils are left out: KOReader has neither.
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
local Device = require("device")
local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local _ = require("gettext")
local Screen = Device.screen

local Choice = require("pbui/choice")
local DragScroll = require("pbui/dragscroll")
local FilterPopup = require("pbui/filterpopup")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local PageButtons = require("pbui/pagebuttons")
local Theme = require("pbui/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local MAIN_PT = 8      -- GlobalValues.defaultFontSize: the page, whatever the text size
local FADE = 44        -- appHeaderFadeSize, in dp

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end

local Notes = {}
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
Notes.COLORS = { "blue", "purple", "yellow", "green" }

function Notes.sortMode()
    return G_reader_settings:readSetting(Notes.SORT_SETTING) or "page_asc"
end

local function group(row)
    if row.dict then return "dict" end
    return row.kind == "note" and "comment" or "highlight"
end

function Notes:matches(row)
    local f = self.filter or "all"
    if f == "all" then return true end
    if group(row) ~= f then return false end
    return not (f == "highlight" and self.filter_color) or row.item.color == self.filter_color
end

function Notes:load()
    local ui = self.ui
    local all = {}
    if ui.annotation and ui.bookmark then
        for i, item in ipairs(ui.annotation.annotations or {}) do
            local kind = ui.bookmark.getBookmarkType(item)
            if kind == "highlight" or kind == "note" then
                local pageno = item.pageno or (ui.rolling and ui.document:getPageFromXPointer(item.page) or item.page)
                local dict = item.pbui_dict
                if dict and dict.note ~= item.note then dict = nil end
                table.insert(all, { item = item, kind = kind, pageno = pageno, dict = dict, index = i })
            end
        end
    end
    -- The filter's counts
    local counts = { all = #all, highlight = 0, comment = 0, dict = 0, colors = {} }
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

-- Layout --------------------------------------------------------------------------------

function Notes:free()
    for _, row in ipairs(self.rows or {}) do
        if row.text_box then row.text_box:free() end
        if row.note_box then row.note_box:free() end
        for _, b in ipairs(row.sense_boxes or {}) do b:free() end
        if row.context_bb then row.context_bb:free() end
        row.text_box, row.note_box, row.sense_boxes, row.context_bb = nil, nil, nil, nil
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
    local m = self.m
    local icon_x = m.type_x + (m.type_x - m.arrow_x)
    return icon_x, icon_x + m.icon_w + fd(28)
end

function Notes:dictHeight(row)
    local m = self.m
    local _, text_x = self:dictColumns()
    local w = m.col_r - text_x
    local h = m.header_h
    if not row.sense_boxes then
        row.sense_boxes = {}
        for _, s in ipairs(row.dict.senses or {}) do
            local text = s.pos and (s.pos .. "\n" .. s.text) or s.text
            table.insert(row.sense_boxes, TextBoxWidget:new{ text = text, face = Theme.face_points(self:mainPt()), width = w })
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
    c = require("pbui/dictionary").context(c.before, c.word, c.after)
    local before, word = c.before, c.word
    local tb = TextBoxWidget:new{ text = before .. word .. c.after, face = Theme.face_points(self:mainPt()), width = w }
    local h = tb:getSize().h
    local bb = Draw.buffer(w, h, Screen.bb)
    bb:fill(Blitbuffer.COLOR_WHITE)
    tb:paintTo(bb, 0, 0)
    local first = #util.splitToChars(before) + 1
    local last = first + #util.splitToChars(word) -- the character after it
    local lh = tb.line_height_px
    -- Character by character, so a word broken over two lines is inverted on both
    for i = first, last - 1 do
        local x1, y1 = tb:_getXYForCharPos(i)
        local x2, y2 = tb:_getXYForCharPos(i + 1)
        if y2 ~= y1 or x2 <= x1 then x2 = x1 + Draw.textWidth(util.splitToChars(word)[i - first + 1] or "", tb.face) end
        bb:invertRect(x1, y1, math.max(0, math.min(w, x2) - x1), lh)
    end
    tb:free()
    return bb
end

-- A row's height: the header, and when it's open, the text and the note
function Notes:rowHeight(row)
    if row.header then return dp(56) end -- listElementHeight
    local m = self.m
    local h = m.header_h
    if not self.open[row.item] then return h end
    if row.dict then return self:dictHeight(row) end
    local w = m.col_r - m.type_x
    if not row.text_box then
        row.text_box = TextBoxWidget:new{ text = row.item.text or "", face = Theme.face_points(self:mainPt()), width = w }
    end
    h = h + row.text_box:getSize().h
    if row.item.note and row.item.note ~= "" then
        if not row.note_box then
            row.note_box = TextBoxWidget:new{
                text = row.item.note, face = Theme.face_points(self:mainPt()), width = w - 2 * fd(22.5),
            }
        end
        -- dp(5.5) between, the pointer above the box, dp(10) + dp(12) around the text
        local pointer = Icons.widget("note_comment_pointer")
        h = h + dp(5.5) + (pointer and pointer:getSize().h or 0) + row.note_box:getSize().h + dp(22)
    end
    return h + dp(5.5) * 2
end

function Notes:layout(body)
    self.body = body
    self:free()
    self:load()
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

-- Painting ------------------------------------------------------------------------------

-- Fades out the end of a line over FADE: lighter column by column, to white
local function fadeEnd(bb, x, y, w, h)
    local f = math.min(dp(FADE), w)
    for i = 0, f - 1 do
        local amount = (i + 1) / f
        Draw.lighten(bb, x + w - f + i, y, 1, h, amount)
    end
end

function Notes:paintBar(bb, row, x, y, h)
    -- The firmware colours it on colour screens only; elsewhere it's the background
    if not (Device:hasColorScreen() and Screen.isColorEnabled and Screen:isColorEnabled()) then return end
    local color = self.ui.highlight and self.ui.highlight:getHighlightColor(row.item.color)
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
    local face = Theme.face_points(8.16) -- Heading5
    local text = (row.header ~= "" and row.header or _("Without a chapter")):upper()
    local TextWidget = require("ui/widget/textwidget")
    local t = TextWidget:new{ text = text, face = face, fgcolor = Blitbuffer.gray(0.5) }
    local size = t:getSize()
    local w = b.w - 2 * side
    local ty = ry + math.floor((row.h - size.h) / 2) + fd(10)
    if size.w <= w then
        t:paintTo(bb, b.x + side + math.floor((w - size.w) / 2), ty)
    else
        -- Cut short at its start, which fades in
        t:paintTo(bb, b.x + side + w - size.w, ty)
        Draw.fill(bb, b.x, ry, side, row.h - 1, Theme.WHITE)
        local f = math.min(dp(FADE), w)
        for i = 0, f - 1 do
            Draw.lighten(bb, b.x + side + i, ry, 1, row.h - 1, 1 - (i + 1) / f)
        end
    end
    t:free()
    Draw.fill(bb, b.x + side, ry + row.h - 1, w, 1, Theme.BLACK)
end

function Notes:paintRow(bb, row, ry)
    if row.header then return self:paintHeading(bb, row, ry) end
    local m, b = self.m, self.body
    local x0 = b.x
    local open = self.open[row.item]
    Draw.fill(bb, x0, ry, b.w, row.h, Theme.WHITE)
    self:paintBar(bb, row, x0, ry, row.h)

    local hh = m.header_h - Theme.line
    local arrow = open and "desktop_arrow_down_joystick" or "desktop_arrow_right"
    if self.pressed and self.pressed.row == row and self.pressed.part == "arrow" then
        Draw.iconInverted(bb, arrow, Geom:new{ x = x0 + m.arrow_x, y = ry, w = m.arrow_w, h = hh })
    else
        Draw.icon(bb, arrow, Geom:new{ x = x0 + m.arrow_x, y = ry, w = m.arrow_w, h = hh })
    end
    Draw.icon(bb, row.dict and "note_translation" or (row.kind == "note" and "note_comment" or "note_highlight"),
        Geom:new{ x = x0 + m.type_x, y = ry, w = m.icon_w, h = hh })

    -- The page on the right, bold while pressed
    local page_pressed = self.pressed and self.pressed.row == row and self.pressed.part == "page"
    local page = row.pageno and ("→ " .. row.pageno) or "→"
    local face = Theme.face_points(MAIN_PT, page_pressed)
    local pw = math.max(fd(80), Draw.textWidth(page, face))
    row.page_rect = Geom:new{ x = x0 + m.col_r - pw, y = ry, w = pw, h = hh }

    -- The line: the text closed, the date open, faded at its end
    local tx = x0 + m.text_x
    local tw = row.page_rect.x - fd(22.5) - tx
    local line = (open and not row.dict) and noteDate(row.item.datetime) or (row.item.text or ""):gsub("%s+", " ")
    local sizes = Notes.TEXT_SIZES[self:textSize()]
    local lface = Theme.face_points(open and sizes.header or sizes.main)
    local TextWidget = require("ui/widget/textwidget")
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
        local y = ry + m.header_h
        row.text_box:paintTo(bb, x0 + m.type_x, y)
        y = y + row.text_box:getSize().h
        if row.note_box then
            local pointer = Icons.widget("note_comment_pointer")
            local ph = pointer and pointer:getSize().h or 0
            y = y + dp(5.5) + ph
            local box = Geom:new{ x = x0 + m.type_x, y = y, w = m.col_r - m.type_x, h = row.note_box:getSize().h + dp(22) }
            -- Rounded unless it starts above the screen: the C corners take unsigned
            -- coordinates (and it's under the header there anyway)
            bb:paintBorder(box.x, box.y, box.w, box.h, Theme.line, Theme.BLACK, box.y >= 0 and math.floor(ph / 2) or 0)
            if pointer then pointer:paintTo(bb, box.x + dp(16), box.y - ph + Theme.line) end
            row.note_box:paintTo(bb, box.x + fd(22.5), box.y + dp(10))
        end
    end

    -- The dotted line along the bottom of the row's column
    Draw.dottedLine(bb, x0 + m.col_x, ry + row.h - Theme.line, m.col_r - m.col_x, Theme.BLACK)
    if self.pressed and self.pressed.row == row and self.pressed.part == "row" then
        -- defaultPressedFrameBorderWidth: 3 px on the Era Color. The same side margin both
        -- sides (TouchNoteView.qml): only the column stops pixelsFromDesign(26) short
        bb:paintBorder(x0 + m.col_x, ry, self.body.w - 2 * m.col_x, row.h, math.max(1, math.floor(3 * Theme.dp_scale / 2.175 + 0.5)), Theme.BLACK)
    end
end

-- An open dictionary note's senses and the text around the word
function Notes:paintDict(bb, row, ry)
    local m, b = self.m, self.body
    local x0 = b.x
    local icon_x, text_x = self:dictColumns()
    local y = ry + m.header_h
    for _, box in ipairs(row.sense_boxes) do
        y = y + dp(10)
        Draw.icon(bb, "note_dictionary", Geom:new{ x = x0 + icon_x, y = y, w = m.icon_w, h = m.icon_w })
        box:paintTo(bb, x0 + text_x, y)
        y = y + box:getSize().h + dp(10)
    end
    local c = row.dict.context
    if not c then return end
    Draw.fill(bb, x0 + m.type_x - dp(5), y, m.col_r - m.type_x + dp(5), Theme.line, Theme.BLACK)
    y = y + Theme.line + dp(10)
    Draw.icon(bb, "note_context_quote", Geom:new{ x = x0 + icon_x, y = y, w = m.icon_w, h = m.icon_w })
    local cb = row.context_bb
    Draw.blitFrom(bb, cb, x0 + text_x, y, 0, 0, cb:getWidth(), cb:getHeight())
end

function Notes:paintEmpty(bb)
    local b = self.body
    local side = fd(140)
    local w = b.w - 2 * side
    local y = b.y + math.floor(b.h / 2) - dp(40)
    local parts = { { _("There are no notes yet."), true },
        { _("Please, long tap on a text in a book to quickly create a note."), false } }
    if (self.total or 0) > 0 then
        -- Some notes, none the filter shows: its message, under its icon
        local f = Notes.FILTERS[self.filter or "all"]
        parts = { { f.empty, true } }
        local icon = Icons.widget(f.icon)
        if icon then
            local size = icon:getSize()
            icon:paintTo(bb, b.x + math.floor((b.w - size.w) / 2), y - size.h - dp(10))
        end
    end
    for i, part in ipairs(parts) do
        local tb = TextBoxWidget:new{ text = part[1], face = Theme.face("body", part[2]), width = w, alignment = "center" }
        tb:paintTo(bb, b.x + side, y)
        y = y + tb:getSize().h + (i == 1 and dp(10) or 0)
        tb:free()
    end
end

function Notes:anyClosed()
    for _, row in ipairs(self.rows) do
        if row.item and not self.open[row.item] then return true end
    end
    return false
end

function Notes:buttonRect()
    if #self.rows == 0 then return nil end
    local b = self.body
    local h = fd(105)
    local w = b.w - 2 * dp(82) - 2 * dp(27)
    return Geom:new{ x = b.x + math.floor((b.w - w) / 2), y = b.y + b.h - h, w = w, h = h }
end

function Notes:paintTo(bb)
    local b = self.body
    Draw.fill(bb, b.x, b.y, b.w, b.h, Theme.WHITE)
    if #self.rows == 0 then
        self:paintEmpty(bb)
        return
    end
    local oy = b.y - self.scroll.offset
    for _, row in ipairs(self.rows) do
        local ry = oy + row.y
        if ry + row.h > b.y and ry < b.y + b.h then self:paintRow(bb, row, ry) end
    end
    self.page_buttons = nil
    if self.content_h > b.h then
        self.page_buttons = PageButtons:new(b)
        self.page_buttons:paintTo(bb, self.pressed_page)
        self.scroll:paintBar(bb, Geom:new{ x = b.x, y = b.y, w = b.w, h = b.h - self.page_buttons.h - dp(2.16) })
    end
    local button = self:buttonRect()
    if button then
        local pressed = self.pressed_button
        Draw.topRoundedBox(bb, button, dp(5.4), Theme.BLACK, pressed and Theme.BLACK or Theme.WHITE)
        local text = self:anyClosed() and _("Expand all") or _("Collapse all")
        Draw.text(bb, text:upper(), Theme.face("body"), button, nil, pressed and Theme.WHITE or Theme.BLACK)
    end
end

-- Gestures ------------------------------------------------------------------------------

function Notes:onTap(pos)
    if self.scroll.dragging or not hit(self.body, pos) then return end
    local screen = self.screen
    local button = self:buttonRect()
    if button and hit(button, pos) then
        screen:press(button, function(on) self.pressed_button = on end, function()
            local open = self:anyClosed()
            for _, row in ipairs(self.rows) do
                if row.item then self.open[row.item] = open or nil end
            end
            self:refresh()
        end)
        return
    end
    if self.page_buttons then
        local which = self.page_buttons:hit(pos)
        if which then
            local rect = which == "up" and self.page_buttons.up or self.page_buttons.down
            screen:press(rect, function(on) self.pressed_page = on and which or nil end, function()
                local step = self.body.h - self.page_buttons.h
                self.scroll:scrollTo(self.scroll.offset + (which == "up" and -1 or 1) * step, "partial")
            end)
            return
        end
    end
    local oy = self.body.y - self.scroll.offset
    for _, row in ipairs(self.rows) do
        local r = Geom:new{ x = self.body.x, y = oy + row.y, w = self.body.w, h = row.h }
        if row.header and hit(r, pos) then return end
        if hit(r, pos) then
            if row.page_rect and hit(row.page_rect, pos) and pos.y < r.y + self.m.header_h then
                -- The page: go to the note
                screen:press(row.page_rect, function(on) self.pressed = on and { row = row, part = "page" } or nil end,
                    function() self:goTo(row) end)
            else
                local part = pos.x < self.body.x + self.m.type_x and pos.y < r.y + self.m.header_h and "arrow" or "row"
                screen:press(r, function(on) self.pressed = on and { row = row, part = part } or nil end, function()
                    self.open[row.item] = not self.open[row.item] or nil
                    self:refresh()
                end)
            end
            return
        end
    end
end

-- The header's buttons -------------------------------------------------------------------

-- The filter's choices: title, icon in the list, icon in the header, message when empty
Notes.FILTERS = {
    all = { title = _("All Notes"), icon = "note", header = "empik_filter" },
    highlight = { title = _("Highlights"), icon = "marker_tr", header = "filtered_highlights",
        empty = _("There are no highlights in this book yet.") },
    comment = { title = _("Comments"), icon = "synopsis_notes_comment", header = "filtered_comment",
        empty = _("There are no comments in this book yet.") },
    dict = { title = _("Dictionary notes"), icon = "translation", header = "filtered_translations",
        empty = _("There are no dictionary notes in this book yet.") },
}
local FILTER_ORDER = { "all", "highlight", "comment", "dict" }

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

function Notes:onHeaderButton(id, rect)
    if id ~= "filter" and id ~= "sort" then return end
    local function closed()
        self.popup_open = nil
        self.screen:redraw(rect)
    end
    self.popup_open = id
    self.screen:redraw(rect)
    local choices = {}
    if id == "filter" then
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
                    for _j, name in ipairs(Notes.COLORS) do table.insert(swatches, self:colorOf(name)) end
                    local sub = { { text = _("All"), swatches = swatches, count = counts.highlight,
                                    checked = self.filter == "highlight" and not self.filter_color,
                                    callback = function() closed(); self:setFilter("highlight", nil) end } }
                    for _j, name in ipairs(Notes.COLORS) do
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
        FilterPopup:new{ header = _("Filter by"), choices = choices, below = rect, on_cancel = closed }:show()
    else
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
    if self.scroll.dragging or not hit(self.body, pos) then return end
    local oy = self.body.y - self.scroll.offset
    for _i, row in ipairs(self.rows) do
        local r = Geom:new{ x = self.body.x, y = oy + row.y, w = self.body.w, h = row.h }
        if row.header and hit(r, pos) then return end
        if hit(r, pos) then
            -- Kept on the screen: a row taller than the list points at its part in sight
            local top = math.max(r.y, self.body.y)
            local bottom = math.min(r.y + r.h, self.body.y + self.body.h)
            -- The row's pressed frame flashes first, as on a tap (the firmware's)
            self.screen:press(r, function(on) self.pressed = on and { row = row, part = "row" } or nil end, function()
                self.screen:redraw(r)
                Choice:new{
                    row = Geom:new{ x = r.x, y = top, w = r.w, h = bottom - top },
                    choices = { { text = _("Delete note"), icon = "trash" } },
                    on_choose = function() self:delete(row) end,
                }:show()
            end)
            return
        end
    end
end

function Notes:delete(row)
    local ui = self.ui
    for i, a in ipairs(ui.annotation.annotations) do
        if a == row.item then
            ui.highlight:deleteHighlight(i)
            break
        end
    end
    self.open[row.item] = nil
    self:layout(self.body)
    self.screen:redraw(self.body)
end

function Notes:goTo(row)
    local ui = self.ui
    self.screen:onClose()
    if ui.link then ui.link:addCurrentLocationToStack() end
    ui.bookmark:gotoBookmark(row.item.page, row.item.pos0)
end

function Notes:onPan(ges) self.scroll:onPan(ges) end
function Notes:onPanRelease() self.scroll:onPanRelease() end
function Notes:onSwipe(ges) return self.scroll:onSwipe(ges) end
function Notes:cancel() if self.scroll then self.scroll:cancel() end end

return Notes
