--[[--
The Contents screen's book info tab: the firmware's Book info page, as PBookOrbit
reproduces it (its BookInfoPage.qml, InfoField.qml, InfoCells.qml and InfoPage.qml),
checked against the reader's capture (`contents-info`).

- The cover on the left, dp(197) x dp(297); beside it, dp(15) on, the favourites heart,
  then Title, Author, Series (only for a book in one) and File name: a bold label over the value (a size smaller),
  with a dotted
  line under each (spaced to match the capture; see Info:layout). The file name is underlined, with the
  theme's folder after it; tapping it shows the file in KOReader's file browser.
- dp(18) on, ADDED, SIZE and FORMAT side by side, dp(82) high, between dotted lines, with
  dotted dividers dp(13) short of them; grey capital labels over the values. The file
  name has no line of its own: the boxes' top line follows it.
- dp(16) on, the book's annotation, under a bold label, in the larger body text,
  justified.
- Margins dp(26) at the sides and dp(20) at the top. It scrolls with the finger, with the
  page buttons and a scroll bar when it doesn't fit, and room at the end for the buttons.
- CHOOSE ACTION between the page buttons, dp(384) wide, rounded at the top and running
  off the bottom, with the theme's arrow_up after it. Its menu has Add to Collection.

The heart is KOReader's favorites collection. KOReader doesn't know when a book was added,
so ADDED is when its file was last changed.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local ReadCollection = require("readcollection")
local RenderImage = require("ui/renderimage")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local _ = require("gettext")

local Book = require("pbui/book")
local Choice = require("pbui/choice")
local DragScroll = require("pbui/dragscroll")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local PageButtons = require("pbui/pagebuttons")
local Theme = require("pbui/theme")

local dp = Theme.dp
local GREY = Blitbuffer.gray(0x80 / 0xFF)

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end

local Info = {}
Info.__index = Info

--- ui; screen is set by the Contents screen.
function Info:new(o)
    return setmetatable(o, self)
end

-- The book's details ---------------------------------------------------------------------

-- As the firmware shows a path: the device's memory as "Internal memory"
local function devicePath(file)
    return (file:gsub("^/mnt/ext1/", "Internal memory/"):gsub("^/mnt/ext2/", "SD card/"))
end

local function friendlySize(bytes)
    if not bytes then return "" end
    if bytes >= 1000 * 1000 then return string.format("%.1f MB", bytes / 1000 / 1000) end
    if bytes >= 1000 then return string.format("%.1f kB", bytes / 1000) end
    return bytes .. " B"
end

function Info:details()
    local ui = self.ui
    local props = ui.doc_props or {}
    local file = ui.document and ui.document.file or ""
    local authors = props.authors and props.authors:gsub("\n", ", ") or ""
    local series = props.series or ""
    if series ~= "" and props.series_index then series = series .. " - " .. props.series_index end
    local attr = lfs.attributes(file) or {}
    local description = props.description or ""
    if util.htmlToPlainTextIfHtml then description = util.htmlToPlainTextIfHtml(description) end
    return {
        file = file,
        title = Book.title(ui),
        authors = authors,
        series = series,
        path = devicePath(file),
        added = attr.modification and os.date("%d/%m/%y %H:%M", attr.modification) or "",
        size = friendlySize(attr.size),
        format = (file:match("%.([^./]+)$") or ""):upper() .. " " .. _("file"),
        description = description,
    }
end

function Info:isFavorite()
    local file = self.ui.document and self.ui.document.file
    return file and ReadCollection:isFileInCollection(file, ReadCollection.default_collection_name) or false
end

function Info:toggleFavorite()
    local file = self.ui.document.file
    local name = ReadCollection.default_collection_name
    if self:isFavorite() then
        ReadCollection:removeItem(file, name)
    else
        ReadCollection:addItem(file, name)
        ReadCollection:write({ [name] = true })
    end
end

-- Layout --------------------------------------------------------------------------------

-- Text wrapped to a width; freed by Info:free()
function Info:textBox(text, face, w, opts)
    local tb = TextBoxWidget:new{
        text = text ~= "" and text or " ", face = face, width = w,
        justified = opts and opts.justified, fgcolor = opts and opts.color,
    }
    table.insert(self.boxes, tb)
    return tb
end

function Info:free()
    for _, tb in ipairs(self.boxes or {}) do tb:free() end
    self.boxes = {}
    if self.cover_bb then
        self.cover_bb:free()
        self.cover_bb = nil
    end
end

function Info:layout(body)
    self.body = body
    self:free()
    local d = self:details()
    self.d = d
    local side = dp(26)
    local w = body.w - 2 * side
    local blocks = {}
    self.blocks = blocks
    local y = dp(20)

    -- The cover, and the fields beside it
    self.cover = Geom:new{ x = side, y = y, w = dp(197), h = dp(297) }
    local fx = side + self.cover.w + dp(15)
    local fw = body.w - side - fx
    local icon = Theme.icon_size
    -- The heart's own image has room around it: its box sits a little left of the fields
    self.heart = Geom:new{ x = fx - dp(9), y = y - dp(4), w = icon, h = icon }
    local fy = self.heart.y + self.heart.h + dp(8)
    -- Measured on the capture: bold labels in the body size, values a size smaller
    local label_face, value_face = Theme.face("body", true), Theme.face("body_small")
    -- As on the captures: Author even when empty or there are several, Series only when
    -- the book is in one
    local fields = { { _("Title"), d.title }, { _("Author"), d.authors } }
    if d.series ~= "" then table.insert(fields, { _("Series"), d.series }) end
    table.insert(fields, { _("File name"), d.path, link = true, no_line = true })
    for _, f in ipairs(fields) do
        local label = self:textBox(f[1], label_face, fw)
        local value = self:textBox(f[2], value_face, fw - (f.link and icon or 0))
        local block = { kind = "field", x = fx, y = fy, w = fw, label = label, value = value, link = f.link,
            no_line = f.no_line }
        -- KOReader's text boxes are taller than Qt's lines (the space is under the text),
        -- so the gaps here are smaller than the firmware's dp(6) and dp(9) to come out the
        -- same as the capture
        block.value_y = fy + label:getSize().h
        local value_h = f[2] ~= "" and value:getSize().h or value.line_height_px
        block.line_y = block.value_y + value_h + dp(3)
        block.h = f.no_line and (block.value_y + value_h - fy) or (block.line_y + dp(14) - fy)
        table.insert(blocks, block)
        fy = fy + block.h
    end
    -- The row of boxes dp(18) under the cover (40 px on the capture), or the file name
    y = math.max(self.cover.y + self.cover.h, fy) + dp(18)

    -- ADDED, SIZE, FORMAT
    table.insert(blocks, { kind = "cells", x = side, y = y, w = w, h = dp(82), cells = {
        { _("Added"), d.added }, { _("Size"), d.size }, { _("Format"), d.format },
    } })
    y = y + dp(82) + dp(16)

    -- The annotation
    if d.description ~= "" then
        local label = self:textBox(_("Annotation"), label_face, w)
        local value = self:textBox(d.description, Theme.face("body_large"), w, { justified = true })
        local block = { kind = "field", x = side, y = y, w = w, label = label, value = value, no_line = true }
        block.value_y = y + label:getSize().h
        block.h = block.value_y + value:getSize().h - y
        table.insert(blocks, block)
        y = y + block.h
    end

    self.content_h = y + dp(26) + Theme.fromDesign(105)
    if not self.scroll then
        self.scroll = DragScroll:new{
            area = function() return self.body end,
            height = function() return self.content_h end,
            redraw = function(mode) self.screen:redraw(self.body, mode) end,
        }
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
end

-- Painting ------------------------------------------------------------------------------

-- Whether there's a cover, for dithered refreshes (Contents:layout)
function Info:hasPicture()
    return self:coverImage() ~= nil
end

-- The cover, fitted into its box, made once
function Info:coverImage()
    if self.cover_bb == nil then
        self.cover_bb = false
        local ok, bb = pcall(function() return self.ui.document:getCoverPageImage() end)
        if ok and bb then
            local bw, bh = bb:getWidth(), bb:getHeight()
            local scale = math.min(self.cover.w / bw, self.cover.h / bh)
            self.cover_bb = RenderImage:scaleBlitBuffer(bb, math.floor(bw * scale + 0.5), math.floor(bh * scale + 0.5), true)
        end
    end
    return self.cover_bb or nil
end

function Info:paintField(bb, b, oy)
    b.label:paintTo(bb, self.body.x + b.x, oy + b.y)
    local vy = oy + b.value_y
    b.value:paintTo(bb, self.body.x + b.x, vy)
    if b.link then
        -- Underlined, line by line, then the folder after the last line
        local lh = b.value.line_height_px
        local last_w = 0
        for i, line in ipairs(b.value.vertical_string_list or {}) do
            local lw = line.width or 0
            local uy = vy + i * lh - math.max(1, math.floor(lh / 8))
            Draw.fill(bb, self.body.x + b.x, uy, lw, Theme.line, Theme.BLACK)
            last_w = lw
        end
        local lines = #(b.value.vertical_string_list or {})
        local icon = Theme.icon_size
        self.folder = Geom:new{
            x = self.body.x + b.x + last_w + dp(4), y = vy + math.max(0, lines - 1) * lh + math.floor((lh - icon) / 2),
            w = icon, h = icon,
        }
        Draw.icon(bb, "folder_open", Geom:new{ x = self.folder.x - math.floor(icon / 4), y = self.folder.y, w = icon, h = icon })
        self.path_rect = Geom:new{ x = self.body.x + b.x, y = vy, w = b.w, h = math.max(1, lines) * lh }
    end
    if not b.no_line then
        Draw.dottedLine(bb, self.body.x + b.x, oy + b.line_y, b.w, Theme.BLACK)
    end
end

function Info:paintCells(bb, b, oy)
    local x, y = self.body.x + b.x, oy + b.y
    Draw.dottedLine(bb, x, y, b.w, Theme.BLACK)
    Draw.dottedLine(bb, x, y + b.h - Theme.line, b.w, Theme.BLACK)
    local cw = math.floor(b.w / #b.cells)
    local face = Theme.face("body")
    local lh = Theme.line_height("body")
    for i, cell in ipairs(b.cells) do
        local cx = x + (i - 1) * cw
        if i > 1 then
            Draw.dottedLineDown(bb, cx, y + dp(13), b.h - 2 * dp(13), Theme.BLACK)
        end
        local ty = y + math.floor((b.h - 2 * lh - dp(8)) / 2)
        local tw = cw - 2 * dp(11)
        Draw.text(bb, cell[1]:upper(), face, Geom:new{ x = cx + dp(11), y = ty, w = tw, h = lh }, "left", GREY)
        Draw.text(bb, cell[2], face, Geom:new{ x = cx + dp(11), y = ty + lh + dp(8), w = tw, h = lh }, "left")
    end
end

function Info:paintButton(bb)
    local b = self.body
    local ph = Theme.fromDesign(105)
    local w = dp(384)
    local rect = Geom:new{ x = b.x + math.floor((b.w - w) / 2), y = b.y + b.h - ph, w = w, h = ph }
    self.button = rect
    local pressed = self.pressed == "action"
    Draw.topRoundedBox(bb, rect, dp(6), Theme.BLACK, pressed and Theme.BLACK or Theme.WHITE)
    local text = _("Choose action"):upper()
    local face = Theme.face("body")
    local arrow = Icons.widget(pressed and "arrow_up_inv" or "arrow_up")
    local aw = arrow and arrow:getSize().w or 0
    local tw = Draw.textWidth(text, face)
    local total = tw + dp(8) + aw
    local tx = rect.x + math.floor((rect.w - total) / 2)
    Draw.text(bb, text, face, Geom:new{ x = tx, y = rect.y, w = tw, h = ph }, "left", pressed and Theme.WHITE or Theme.BLACK)
    if arrow then
        local s = arrow:getSize()
        arrow:paintTo(bb, tx + tw + dp(8), rect.y + math.floor((ph - s.h) / 2))
    end
end

function Info:paintTo(bb)
    local b = self.body
    Draw.fill(bb, b.x, b.y, b.w, b.h, Theme.WHITE)
    local oy = b.y - self.scroll.offset

    -- The cover, with a thin frame
    local c = self.cover
    local cover = self:coverImage()
    if cover then
        local cw, ch = cover:getWidth(), cover:getHeight()
        local cx, cy = b.x + c.x + math.floor((c.w - cw) / 2), oy + c.y
        Draw.blitFrom(bb, cover, cx, cy, 0, 0, cw, ch)
        bb:paintBorder(cx, cy, cw, ch, Theme.line, Theme.BLACK)
    else
        bb:paintBorder(b.x + c.x, oy + c.y, c.w, c.h, Theme.line, Theme.BLACK)
    end

    local heart = Geom:new{ x = b.x + self.heart.x, y = oy + self.heart.y, w = self.heart.w, h = self.heart.h }
    self.heart_rect = heart
    Draw.icon(bb, self:isFavorite() and "sort_by_favorite_painted" or "sort_by_favorite", heart)

    for _, block in ipairs(self.blocks) do
        if block.kind == "field" then self:paintField(bb, block, oy) else self:paintCells(bb, block, oy) end
    end

    self.page_buttons = nil
    if self.content_h > b.h then
        self.page_buttons = PageButtons:new(b)
        self.page_buttons:paintTo(bb, self.pressed_page)
        self.scroll:paintBar(bb, Geom:new{ x = b.x, y = b.y, w = b.w, h = b.h - self.page_buttons.h - dp(2.16) })
    end
    self:paintButton(bb)
end

-- CHOOSE ACTION's menu: in the firmware's reader, only Add to Collection. It's KOReader's
-- collections, through the same "Collections…" its file browser offers, so adding and
-- removing work as they do there; the heart is redrawn after, favorites being one of them.
function Info:chooseAction()
    local collections = self.ui.collections
    local file = self.d.file
    -- The button unpressed on screen first: the menu fades what's on the screen as it opens
    self.screen:redraw(self.button)
    UIManager:forceRePaint()
    Choice:new{
        area = self.body,
        choices = { { text = _("Add to Collection"), icon = "book_card_addshelf" } },
        on_choose = function()
            if not collections or not collections.genAddToCollectionButton then return end
            local button = collections:genAddToCollectionButton(file, nil, function()
                self.screen:redraw(self.body)
            end)
            button.callback()
        end,
    }:show()
end

-- Gestures ------------------------------------------------------------------------------

function Info:onTap(pos)
    if self.scroll.dragging or not hit(self.body, pos) then return end
    local screen = self.screen
    if self.button and hit(self.button, pos) then
        screen:press(self.button, function(on) self.pressed = on and "action" or nil end, function()
            self:chooseAction()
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
    if self.heart_rect and hit(self.heart_rect, pos) then
        self:toggleFavorite()
        screen:redraw(self.heart_rect)
        return
    end
    if (self.path_rect and hit(self.path_rect, pos)) or (self.folder and hit(self.folder, pos)) then
        -- The file in KOReader's file browser, as the firmware's folder opens its library
        -- (as KOReader's own Home does: the reader closed, then the browser on the file)
        local ui, file = self.ui, self.d.file
        screen:onClose()
        ui:onClose()
        ui:showFileManager(file)
    end
end

function Info:onPan(ges) self.scroll:onPan(ges) end
function Info:onPanRelease() self.scroll:onPanRelease() end
function Info:onSwipe(ges) return self.scroll:onSwipe(ges) end
function Info:cancel() if self.scroll then self.scroll:cancel() end end

return Info
