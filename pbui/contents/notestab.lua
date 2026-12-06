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

What's under an open row's line depends on its kind: the text and the comment, a
screenshot's crop, a dictionary note's senses and context (noterows.lua, which has the
layouts and their captures).

A long press on a row flashes its pressed frame, then opens the firmware's popup beside it
(`stock-notes-row-menu`), with the firmware's items for its kind (NotesTab:rowChoices): Add
comment, Edit and Delete comment, Rename screenshot, Delete note (a screenshot's files with
it). Rename quote, Edit translated word and Select Multiple are left out (see rowChoices).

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
(NotesTab.TEXT_SIZES), the list following it; ✓ keeps it, × goes back.

Not yet: the saved senses' own ▶ (each opens and closes on the firmware's).
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local TextWidget = require("ui/widget/textwidget")
local _ = require("gettext")
local Screen = Device.screen

local Annotations = require("pbui/notes/annotations")
local Choice = require("pbui/widgets/choice")
local DragScroll = require("pbui/widgets/dragscroll")
local Draw = require("pbui/base/draw")
local FilterPopup = require("pbui/contents/filterpopup")
local Icons = require("pbui/base/icons")
local InputBar = require("pbui/widgets/inputbar")
local NoteKinds = require("pbui/notes/notekinds")
local NoteRows = require("pbui/contents/noterows")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local ScrollList = require("pbui/widgets/scrolllist")
local SnapNote = require("pbui/snap/snapnote")
local Theme = require("pbui/base/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local MAIN_PT = 8 -- GlobalValues.defaultFontSize: the page, whatever the text size
local FADE = 44 -- appHeaderFadeSize, in dp

local NotesTab = ScrollList.into {}
NotesTab.__index = NotesTab

-- The header's text size (NotesFontSizeSettingsPanel.qml): five sizes, in points from its
-- design pixels (x 72 / 300), for the text and for the line of an open row. The firmware's
-- first is its default. Kept between books, as its SynchronizedSettings are.
NotesTab.TEXT_SIZES = {
    { main = 7.2, header = 6.24 },
    { main = 7.68, header = 6.72 },
    { main = 8.16, header = 7.2 },
    { main = 9.6, header = 8.64 },
    { main = 11.04, header = 9.6 },
}

function NotesTab:new(o)
    o = setmetatable(o, self)
    o.open = {}
    return o
end

-- The notes ------------------------------------------------------------------------------

-- What the filter shows: "all", "highlight", "comment" or "dict"; for highlights, a colour
-- or nil for all of them
NotesTab.SORTS = {
    { "page_asc", _("By page: 1-99") },
    { "page_desc", _("By page: 99-1") },
    { "newest", _("Newest first") },
    { "oldest", _("Oldest first") },
    { "chapter", _("By chapter") },
}

local function group(row)
    return row.kind.group
end

function NotesTab:matches(row)
    local f = self.filter or "all"
    if f == "all" then return true end
    if group(row) ~= f then return false end
    return not (f == "highlight" and self.filter_color) or row.item.color == self.filter_color
end

function NotesTab:collectRows()
    local ui = self.ui
    local all = {}
    if ui.annotation and ui.bookmark then
        for i, item in ipairs(ui.annotation.annotations or {}) do
            -- Its kind (notekinds.lua), as its margin icon tells it: page bookmarks have none
            local kind = NoteKinds.of(item)
            if kind then
                local pageno = item.pageno
                    or (ui.rolling and ui.document:getPageFromXPointer(item.page) or item.page)
                table.insert(all, {
                    item = item,
                    kind = kind,
                    layout = NoteRows.of(kind),
                    pageno = pageno,
                    index = i,
                })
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
    local mode = Options.notesSort()
    local function byPage(a, b)
        if (a.pageno or 0) ~= (b.pageno or 0) then return (a.pageno or 0) < (b.pageno or 0) end
        return a.index < b.index
    end
    local cmp = byPage
    if mode == "page_desc" then
        cmp = function(a, b)
            return byPage(b, a)
        end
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
function NotesTab:onShown()
    self.filter, self.filter_color = "all", nil
end

-- "November 25, 2026, 11:57", from KOReader's "2026-11-25 11:57:03"
local MONTHS = {
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
}
function NotesTab:free()
    for _index, row in ipairs(self.rows or {}) do
        if row.layout then row.layout.free(row) end
    end
end

function NotesTab:metrics()
    local w = self.body.w
    local col_x = dp(24)
    local col_r = w - dp(24) - fd(26)
    local arrow = Icons.widget("desktop_arrow_right")
    local arrow_w = arrow and arrow:getSize().w or dp(25)
    local icon = Icons.widget("note_highlight")
    local icon_w = icon and icon:getSize().w or dp(34)
    local type_x = col_x + arrow_w + fd(12)
    return {
        col_x = col_x,
        col_r = col_r,
        arrow_x = col_x,
        arrow_w = arrow_w,
        type_x = type_x,
        icon_w = icon_w,
        text_x = type_x + icon_w,
        header_h = dp(54) + Theme.line,
    }
end

-- A row's height: its line, and when it's open, what its layout shows under it (noterows.lua)
function NotesTab:rowHeight(row)
    if row.header then return dp(56) end -- listElementHeight
    if not self.open[row.item] then return self.m.header_h end
    return row.layout.height(self, row)
end

function NotesTab:layout(body)
    self.body = body
    self:free()
    self:collectRows()
    self.m = self:metrics()
    self:measure()
    if not self.scroll then
        self.scroll = DragScroll:new {
            area = function()
                return self.body
            end,
            height = function()
                return self.content_h
            end,
            redraw = function(mode)
                self.screen:redraw(self.body, mode)
            end,
        }
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
end

function NotesTab:measure()
    local y = 0
    for _index, row in ipairs(self.rows) do
        row.y = y
        row.h = self:rowHeight(row)
        y = y + row.h
    end
    -- Room after the last row for the page buttons, as the firmware's list has
    self.content_h = y + fd(105)
end

--- After a row opens or closes, or all do: measured again, the list where it was.
function NotesTab:refresh()
    self:measure()
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
    self.screen:redraw(self.body)
end

-- Fades w columns of bb from x, h high, a column at a time: toward white at the right if
-- out, else at the left (text cut short, fading out or in)
local function fadeColumns(bb, x, y, w, h, out)
    for i = 0, w - 1 do
        Draw.lighten(bb, x + i, y, 1, h, out and (i + 1) / w or (w - 1 - i) / w)
    end
end

-- The firmware colours the notes' bars on colour screens only; elsewhere they're the background
local function inColour()
    return Device:hasColorScreen() and Screen.isColorEnabled and Screen:isColorEnabled()
end

-- A note's colour, or nil
function NotesTab:barColor(row)
    -- A screenshot without a comment is no highlight: no colour
    if not row.item.drawer then return end
    return self.ui.highlight and self.ui.highlight:getHighlightColor(row.item.color)
end

-- Whether a note shows a colour bar, for dithered refreshes (Contents:layout), as Book
-- info's cover: the colour PocketBooks' saturation boost, as the firmware's colours
function NotesTab:hasPicture()
    if not inColour() then return false end
    for _index, row in ipairs(self.rows or {}) do
        if row.item and (self:barColor(row) or row.layout.picture) then return true end
    end
    return false
end

function NotesTab:paintBar(bb, row, x, y, h)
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
function NotesTab:paintHeading(bb, row, row_y)
    local body = self.body
    local side = dp(15)
    Draw.fill(bb, body.x, row_y, body.w, row.h, Theme.WHITE)
    local face = Theme.facePoints(8.16) -- Heading5
    local text = (row.header ~= "" and row.header or _("Without a chapter")):upper()
    local text_widget = TextWidget:new { text = text, face = face, fgcolor = Theme.GREY }
    local size = text_widget:getSize()
    local w = body.w - 2 * side
    local text_y = row_y + math.floor((row.h - size.h) / 2) + fd(10)
    if size.w <= w then
        text_widget:paintTo(bb, body.x + side + math.floor((w - size.w) / 2), text_y)
    else
        -- Cut short at its start, which fades in
        text_widget:paintTo(bb, body.x + side + w - size.w, text_y)
        Draw.fill(bb, body.x, row_y, side, row.h - 1, Theme.WHITE)
        fadeColumns(bb, body.x + side, row_y, math.min(dp(FADE), w), row.h - 1, false)
    end
    text_widget:free()
    Draw.fill(bb, body.x + side, row_y + row.h - 1, w, 1, Theme.BLACK)
end

function NotesTab:paintRow(bb, row, row_y)
    if row.header then return self:paintHeading(bb, row, row_y) end
    local metrics, body = self.m, self.body
    local body_x = body.x
    local open = self.open[row.item]
    Draw.fill(bb, body_x, row_y, body.w, row.h, Theme.WHITE)
    self:paintBar(bb, row, body_x, row_y, row.h)

    local header_h = metrics.header_h - Theme.line
    local arrow = open and "desktop_arrow_down_joystick" or "desktop_arrow_right"
    if self.pressed and self.pressed.row == row and self.pressed.part == "arrow" then
        Draw.iconInverted(
            bb,
            arrow,
            Geom:new { x = body_x + metrics.arrow_x, y = row_y, w = metrics.arrow_w, h = header_h }
        )
    else
        Draw.icon(
            bb,
            arrow,
            Geom:new { x = body_x + metrics.arrow_x, y = row_y, w = metrics.arrow_w, h = header_h }
        )
    end
    Draw.icon(
        bb,
        row.kind.list_icon,
        Geom:new { x = body_x + metrics.type_x, y = row_y, w = metrics.icon_w, h = header_h }
    )

    -- The page on the right, bold while pressed
    local page_pressed = self.pressed and self.pressed.row == row and self.pressed.part == "page"
    local page = row.pageno and ("→ " .. row.pageno) or "→"
    local face = Theme.facePoints(MAIN_PT, page_pressed)
    local page_w = math.max(fd(80), Draw.textWidth(page, face))
    row.page_rect =
        Geom:new { x = body_x + metrics.col_r - page_w, y = row_y, w = page_w, h = header_h }

    -- The line: the text closed, the date open, faded at its end
    local text_x = body_x + metrics.text_x
    local text_w = row.page_rect.x - fd(22.5) - text_x
    -- Its date while it's open, for most layouts (noterows.lua)
    local line
    if open and row.layout.dated then
        local datetime = row.item.datetime or ""
        local year, month, day, hour, min = datetime:match("^(%d+)-(%d+)-(%d+) (%d+):(%d+)")
        line = year
                and string.format(
                    "%s %d, %s, %s:%s",
                    _(MONTHS[tonumber(month)]),
                    tonumber(day),
                    year,
                    hour,
                    min
                )
            or datetime
    else
        line = row.layout.line(row)
    end
    local sizes = NotesTab.TEXT_SIZES[self:textSize()]
    local lface = Theme.facePoints(open and sizes.header or sizes.main)
    local text_widget = TextWidget:new { text = line, face = lface }
    local size = text_widget:getSize()
    -- Clipped to its space rather than cut short with "…": the end fades out
    text_widget:paintTo(bb, text_x, row_y + math.floor((header_h - size.h) / 2))
    text_widget:free()
    -- Cut off where its space ends (it may have run on to the screen's edge)
    Draw.fill(
        bb,
        text_x + text_w,
        row_y,
        body_x + self.body.w - text_x - text_w,
        header_h,
        Theme.WHITE
    )
    if size.w > text_w then
        -- Fades out the end of the line over FADE: lighter column by column, to white
        local fade = math.min(dp(FADE), text_w)
        fadeColumns(bb, text_x + text_w - fade, row_y, fade, header_h, true)
    end
    -- The page after the line, which may have run under it
    Draw.text(bb, page, face, row.page_rect, "right")

    if open then row.layout.paint(self, bb, row, body_x, row_y) end

    -- The dotted line along the bottom of the row's column
    Draw.dottedLine(
        bb,
        body_x + metrics.col_x,
        row_y + row.h - Theme.line,
        metrics.col_r - metrics.col_x,
        Theme.BLACK
    )
    if self.pressed and self.pressed.row == row and self.pressed.part == "row" then
        -- defaultPressedFrameBorderWidth: 3 pixels. The same side margin both
        -- sides (TouchNoteView.qml): only the column stops pixelsFromDesign(26) short
        bb:paintBorder(
            body_x + metrics.col_x,
            row_y,
            self.body.w - 2 * metrics.col_x,
            row.h,
            3,
            Theme.BLACK
        )
    end
end

-- No notes: the firmware's message; some, but none the filter shows: its message, under
-- its icon (NotesTab.qml's EmptyText)
function NotesTab:paintEmpty(bb)
    if (self.total or 0) > 0 then
        local f = NotesTab.FILTERS[self.filter or "all"]
        return ScrollList.paintEmpty(self, bb, f.empty, f.icon)
    end
    ScrollList.paintEmpty(self, bb, _("There are no notes yet."))
end

function NotesTab:anyClosed()
    for _index, row in ipairs(self.rows) do
        if row.item and not self.open[row.item] then return true end
    end
    return false
end

function NotesTab:buttonText()
    if #self.rows == 0 then return nil end
    return self:anyClosed() and _("Expand all") or _("Collapse all")
end

-- The first row reaching below y (in the content's coordinates): rows run down in order
function NotesTab:firstRowBelow(y)
    local rows = self.rows
    local lo, hi = 1, #rows + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if rows[mid].y + rows[mid].h > y then
            hi = mid
        else
            lo = mid + 1
        end
    end
    return lo
end

-- The row under pos and its rect on the screen, if any
function NotesTab:rowAt(pos)
    local row = self.rows[self:firstRowBelow(pos.y - self.body.y + self.scroll.offset)]
    if not row then return nil end
    local rect = Geom:new {
        x = self.body.x,
        y = self.body.y - self.scroll.offset + row.y,
        w = self.body.w,
        h = row.h,
    }
    if pos:intersectWith(rect) then return row, rect end
end

function NotesTab:paintTo(bb)
    local body = self.body
    Draw.fill(bb, body.x, body.y, body.w, body.h, Theme.WHITE)
    if #self.rows == 0 then
        self:paintEmpty(bb)
        return
    end
    -- Only the rows in sight
    local off = self.scroll.offset
    for i = self:firstRowBelow(off), #self.rows do
        local row = self.rows[i]
        if row.y >= off + body.h then break end
        self:paintRow(bb, row, body.y - off + row.y)
    end
    self:paintPager(bb, self.content_h)
    self:paintButton(bb)
end

--- The control under pos (Overlay.control), if any: Expand all / Collapse all, a page
--- button, a note's page (going to it), or the note (opening or closing it); the note's
--- on the tap only.
function NotesTab:controlAt(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return nil end
    local button = self:buttonAt(pos, function()
        local open = self:anyClosed()
        for _index, row in ipairs(self.rows) do
            if row.item then self.open[row.item] = open or nil end
        end
        self:refresh()
    end) or self:pagerAt(pos)
    if button then return button end
    local row, row_rect = self:rowAt(pos)
    if not row or row.header then return nil end
    if
        row.page_rect
        and pos:intersectWith(row.page_rect)
        and pos.y < row_rect.y + self.m.header_h
    then
        return Overlay.tapOnly(
            Overlay.control(self, "pressed", { row = row, part = "page" }, row.page_rect, function()
                self:goTo(row)
            end)
        )
    end
    local part = pos.x < self.body.x + self.m.type_x
            and pos.y < row_rect.y + self.m.header_h
            and "arrow"
        or "row"
    return Overlay.tapOnly(
        Overlay.control(self, "pressed", { row = row, part = part }, row_rect, function()
            self.open[row.item] = not self.open[row.item] or nil
            self:refresh()
        end)
    )
end

-- The header's buttons -------------------------------------------------------------------

-- The filter's choices: title, icon in the list, icon in the header, message when empty
NotesTab.FILTERS = {
    all = { title = _("All Notes"), icon = "note", header = "empik_filter" },
    highlight = {
        title = _("Highlights"),
        icon = "marker_tr",
        header = "filtered_highlights",
        empty = _("There are no highlights in this book yet."),
    },
    comment = {
        title = _("Comments"),
        icon = "synopsis_notes_comment",
        header = "filtered_comment",
        empty = _("There are no comments in this book yet."),
    },
    screenshot = {
        title = _("Screenshots"),
        icon = "camera",
        header = "filtered_screenshots",
        empty = _("There are no screenshots in this book yet."),
    },
    dict = {
        title = _("Dictionary notes"),
        icon = "translation",
        header = "filtered_translations",
        empty = _("There are no dictionary notes in this book yet."),
    },
}
local FILTER_ORDER = { "all", "highlight", "comment", "screenshot", "dict" }

function NotesTab:colorOf(name)
    local hl = self.ui.highlight
    return hl and hl:getHighlightColor(name, nil, true) or Theme.BLACK
end

local COLOR_NAMES =
    { blue = _("Blue"), purple = _("Purple"), yellow = _("Yellow"), green = _("Green") }

-- The text size ---------------------------------------------------------------------------

--- The text size's step, 1 to 5: one being tried in the header's panel, else the kept one.
function NotesTab:textSize()
    if self.trying_size then return self.trying_size end
    local i = Options.notesTextSize()
    return math.max(1, math.min(#NotesTab.TEXT_SIZES, i))
end

function NotesTab:mainPt()
    return NotesTab.TEXT_SIZES[self:textSize()].main
end

--- Shows the list at a step (the panel's slider), the list where it was. keep: kept as the
--- text size from now on (the panel's ✓); nil step: back to the kept one (its ×).
function NotesTab:setTextSize(step, keep)
    if keep then
        Options.setNotesTextSize(step)
        self.trying_size = nil
    else
        self.trying_size = step
    end
    self:free() -- the rows' text, made again at the size
    if self.body then self:refresh() end
end

--- The header's buttons: filter, sort, text size
function NotesTab:headerButtons()
    local filter = NotesTab.FILTERS[self.filter or "all"]
    return {
        {
            id = "filter",
            icon = filter.header,
            inverted = self.popup_open == "filter",
            badge = self.filter == "highlight" and self.filter_color and self:colorOf(
                self.filter_color
            ) or nil,
        },
        { id = "sort", icon = "bookstore_change_sort_order", inverted = self.popup_open == "sort" },
        { id = "font", icon = "font_size" },
    }
end

function NotesTab:setFilter(filter, color)
    self.filter, self.filter_color = filter, color
    self.scroll.offset = 0
    self:layout(self.body)
    self.screen:redraw()
end

-- The filter popup's choices, each calling closed() before it filters; highlights by
-- colour in a sublist on colour screens
function NotesTab:filterChoices(closed)
    local choices = {}
    local counts = self.counts or { colors = {} }
    for _i, key in ipairs(FILTER_ORDER) do
        local filter = NotesTab.FILTERS[key]
        local choice = {
            text = filter.title,
            icon = filter.icon,
            count = counts[key] or 0,
            checked = (self.filter or "all") == key,
        }
        if key == "all" then choice.count = self.total or 0 end
        if key == "highlight" then
            if self.filter == "highlight" and self.filter_color then
                choice.badge = self:colorOf(self.filter_color)
            end
            choice.callback = function()
                closed()
                self:setFilter("highlight", nil)
            end
            if Device:hasColorScreen() then
                -- By colour: all of them, then each
                local swatches = {}
                for _j, name in ipairs(Annotations.COLORS) do
                    table.insert(swatches, self:colorOf(name))
                end
                local sub = {
                    {
                        text = _("All"),
                        swatches = swatches,
                        count = counts.highlight,
                        checked = self.filter == "highlight" and not self.filter_color,
                        callback = function()
                            closed()
                            self:setFilter("highlight", nil)
                        end,
                    },
                }
                for _j, name in ipairs(Annotations.COLORS) do
                    table.insert(sub, {
                        text = COLOR_NAMES[name],
                        swatches = { self:colorOf(name) },
                        count = counts.colors[name] or 0,
                        checked = self.filter == "highlight" and self.filter_color == name,
                        callback = function()
                            closed()
                            self:setFilter("highlight", name)
                        end,
                    })
                end
                choice.sublist = sub
            end
        else
            choice.callback = function()
                closed()
                self:setFilter(key, nil)
            end
        end
        table.insert(choices, choice)
    end
    return choices
end

function NotesTab:onHeaderButton(id, rect)
    if id ~= "filter" and id ~= "sort" then return end
    local function closed()
        self.popup_open = nil
        self.screen:redraw(rect)
    end
    self.popup_open = id
    self.screen:redraw(rect)
    if id == "filter" then
        FilterPopup:new({
            header = _("Filter by"),
            choices = self:filterChoices(closed),
            below = rect,
            on_cancel = closed,
        }):show()
    else
        local choices = {}
        local mode = Options.notesSort()
        for _i, sort in ipairs(NotesTab.SORTS) do
            table.insert(choices, {
                text = sort[2],
                checked = sort[1] == mode,
                callback = function()
                    closed()
                    Options.setNotesSort(sort[1])
                    self.scroll.offset = 0
                    self:layout(self.body)
                    self.screen:redraw()
                end,
            })
        end
        FilterPopup:new({
            choices = choices,
            plain = true,
            below = rect,
            on_cancel = closed,
        }):show()
    end
end

-- A long press on a row: the firmware's popup beside it, with Delete note
function NotesTab:onHold(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return end
    local row, row_rect = self:rowAt(pos)
    if not row or row.header then return end
    -- Kept on the screen: a row taller than the list points at its part in sight
    local top = math.max(row_rect.y, self.body.y)
    local bottom = math.min(row_rect.y + row_rect.h, self.body.y + self.body.h)
    -- The row's pressed frame flashes first, as on a tap (the firmware's)
    self.screen:pressControl(
        Overlay.control(self, "pressed", { row = row, part = "row" }, row_rect, function()
            self.screen:redraw(row_rect)
            Choice
                :new({
                    row = Geom:new { x = row_rect.x, y = top, w = row_rect.w, h = bottom - top },
                    choices = self:rowChoices(row),
                })
                :show()
        end)
    )
end

-- A row's long-press choices: its kind's items for a row (notekinds.lua), then Delete note.
-- The firmware's items its kinds leave out:
-- - Rename quote (highlights and comments; the `notes-highlight-row-menu` capture): it lets
--   the quote say anything, with no way to see the highlighted text short of its page
--   (user, 2026-12-02);
-- - a dictionary note's Edit translated word, for the same reason: the word is the
--   highlighted text (`notes-dict-row-menu`);
-- - Select Multiple: KOReader has nothing it could act on.
function NotesTab:rowChoices(row)
    local item, highlight = row.item, self.ui.highlight
    local args = {
        on_done = function()
            self:reload()
        end,
        rename = function()
            self:rename(row)
        end,
    }
    local choices = {}
    for _i, entry in ipairs(NoteKinds.menu(item, "row", true)) do
        table.insert(choices, {
            text = entry.text,
            icon = entry.icon,
            callback = function()
                entry.action(highlight, item, args)
            end,
        })
    end
    table.insert(choices, {
        text = _("Delete note"),
        icon = "trash",
        callback = function()
            self:delete(row)
        end,
    })
    return choices
end

-- The list made again from the book's notes, and redrawn
function NotesTab:reload()
    self:layout(self.body)
    self.screen:redraw(self.body)
end

-- Rename screenshot: the firmware's input bar with the name, all selected
function NotesTab:rename(row)
    local item = row.item
    InputBar.rename {
        text = SnapNote.title(item),
        on_enter = function(text)
            SnapNote.rename(self.ui, item, text)
            self:reload()
        end,
    }
end

-- Delete note: asked first, as everywhere (NoteKinds.askDelete), then the list without it
function NotesTab:delete(row)
    NoteKinds.askDelete(self.ui.highlight, row.item, {
        on_done = function()
            self.open[row.item] = nil
            self:reload()
        end,
    })
end

function NotesTab:goTo(row)
    local ui = self.ui
    self.screen:onClose()
    if ui.link then ui.link:addCurrentLocationToStack() end
    -- No marker_xp: KOReader's marker (a black box at the line, a second) isn't the
    -- firmware's
    ui.bookmark:gotoBookmark(row.item.page)
end

return NotesTab
