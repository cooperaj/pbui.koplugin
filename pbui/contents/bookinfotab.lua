--[[--
The Contents screen's book info tab: the firmware's Book info page, as PBookOrbit
reproduces it (its BookInfoPage.qml, InfoField.qml, InfoCells.qml and InfoPage.qml),
checked against the reader's capture (`contents-info`).

- The cover on the left, dp(197) x dp(297); beside it, dp(15) on, the favourites heart,
  then Title, Author, Series (only for a book in one) and File name: a bold label over the value (a
  size smaller), with a dotted line under each (spaced to match the capture; BookInfoTab:layout).
  The file name is underlined, with the theme's folder after it; tapping it shows the file in
  KOReader's file browser.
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
local _ = require("gettext")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

local BookTitle = require("pbui/base/booktitle")
local Choice = require("pbui/widgets/choice")
local DragScroll = require("pbui/widgets/dragscroll")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Overlay = require("pbui/base/overlay")
local ScrollList = require("pbui/widgets/scrolllist")
local Theme = require("pbui/base/theme")

local dp = Theme.dp
local fd = Theme.fromDesign
local GREY = Blitbuffer.gray(0x80 / 0xFF)

local BookInfoTab = Overlay.withTargets(ScrollList.into {})
BookInfoTab.__index = BookInfoTab

--- ui; screen is set by the Contents screen.
function BookInfoTab:new(o)
    return setmetatable(o, self)
end

-- The book's details ---------------------------------------------------------------------

function BookInfoTab:details()
    local ui = self.ui
    local props = ui.doc_props or {}
    local file = ui.document and ui.document.file or ""
    local authors = props.authors and props.authors:gsub("\n", ", ") or ""
    local series = props.series or ""
    if series ~= "" and props.series_index then series = series .. " - " .. props.series_index end
    local attr = lfs.attributes(file) or {}
    local description = props.description or ""
    if util.htmlToPlainTextIfHtml then description = util.htmlToPlainTextIfHtml(description) end
    local bytes = attr.size
    local size = ""
    if bytes then
        if bytes >= 1000 * 1000 then
            size = string.format("%.1f MB", bytes / 1000 / 1000)
        elseif bytes >= 1000 then
            size = string.format("%.1f kB", bytes / 1000)
        else
            size = bytes .. " B"
        end
    end
    -- As the firmware shows a path: the device's memory as "Internal memory"
    local path = file:gsub("^/mnt/ext1/", "Internal memory/"):gsub("^/mnt/ext2/", "SD card/")
    return {
        file = file,
        title = BookTitle.of(ui),
        authors = authors,
        series = series,
        path = path,
        added = attr.modification and os.date("%d/%m/%y %H:%M", attr.modification) or "",
        size = size,
        format = (file:match("%.([^./]+)$") or ""):upper() .. " " .. _("file"),
        description = description,
    }
end

function BookInfoTab:isFavorite()
    local file = self.ui.document and self.ui.document.file
    return file and ReadCollection:isFileInCollection(file, ReadCollection.default_collection_name)
        or false
end

function BookInfoTab:toggleFavorite()
    local file = self.ui.document.file
    local name = ReadCollection.default_collection_name
    if self:isFavorite() then
        ReadCollection:removeItem(file, name)
    else
        ReadCollection:addItem(file, name)
        ReadCollection:write { [name] = true }
    end
end

-- Text wrapped to a width; freed by BookInfoTab:free()
function BookInfoTab:textBox(text, face, w, opts)
    local text_box = TextBoxWidget:new {
        text = text ~= "" and text or " ",
        face = face,
        width = w,
        justified = opts and opts.justified,
        fgcolor = opts and opts.color,
    }
    table.insert(self.boxes, text_box)
    return text_box
end

function BookInfoTab:free()
    for _index, tb in ipairs(self.boxes or {}) do
        tb:free()
    end
    self.boxes = {}
    if self.cover_bb then
        self.cover_bb:free()
        self.cover_bb = nil
    end
end

function BookInfoTab:layout(body)
    self.body = body
    self:free()
    local details = self:details()
    self.d = details
    local side = dp(26)
    local w = body.w - 2 * side
    local blocks = {}
    self.blocks = blocks
    local y = dp(20)

    -- The cover, and the fields beside it
    self.cover = Geom:new { x = side, y = y, w = dp(197), h = dp(297) }
    local field_x = side + self.cover.w + dp(15)
    local field_w = body.w - side - field_x
    local icon = Theme.icon_size
    -- The heart's own image has room around it: its box sits a little left of the fields
    self.heart = Geom:new { x = field_x - dp(9), y = y - dp(4), w = icon, h = icon }
    local field_y = self.heart.y + self.heart.h + dp(8)
    -- Measured on the capture: bold labels in the body size, values a size smaller
    local label_face, value_face = Theme.face("body", true), Theme.face("body_small")
    -- As on the captures: Author even when empty or there are several, Series only when
    -- the book is in one
    local fields = { { _("Title"), details.title }, { _("Author"), details.authors } }
    if details.series ~= "" then table.insert(fields, { _("Series"), details.series }) end
    table.insert(fields, { _("File name"), details.path, link = true, no_line = true })
    for _index, field in ipairs(fields) do
        local label = self:textBox(field[1], label_face, field_w)
        local value = self:textBox(field[2], value_face, field_w - (field.link and icon or 0))
        local block = {
            kind = "field",
            x = field_x,
            y = field_y,
            w = field_w,
            label = label,
            value = value,
            link = field.link,
            no_line = field.no_line,
        }
        -- KOReader's text boxes are taller than Qt's lines (the space is under the text),
        -- so the gaps here are smaller than the firmware's dp(6) and dp(9) to come out the
        -- same as the capture
        block.value_y = field_y + label:getSize().h
        local value_h = field[2] ~= "" and value:getSize().h or value.line_height_px
        block.line_y = block.value_y + value_h + dp(3)
        block.h = field.no_line and (block.value_y + value_h - field_y)
            or (block.line_y + dp(14) - field_y)
        table.insert(blocks, block)
        field_y = field_y + block.h
    end
    -- The row of boxes dp(18) under the cover, or the file name
    y = math.max(self.cover.y + self.cover.h, field_y) + dp(18)

    -- ADDED, SIZE, FORMAT
    table.insert(blocks, {
        kind = "cells",
        x = side,
        y = y,
        w = w,
        h = dp(82),
        cells = {
            { _("Added"), details.added },
            { _("Size"), details.size },
            { _("Format"), details.format },
        },
    })
    y = y + dp(82) + dp(16)

    if details.description ~= "" then
        local label = self:textBox(_("Annotation"), label_face, w)
        local value =
            self:textBox(details.description, Theme.face("body_large"), w, { justified = true })
        local block =
            { kind = "field", x = side, y = y, w = w, label = label, value = value, no_line = true }
        block.value_y = y + label:getSize().h
        block.h = block.value_y + value:getSize().h - y
        table.insert(blocks, block)
        y = y + block.h
    end

    self.content_h = y + dp(26) + fd(105)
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

-- Whether there's a cover, for dithered refreshes (Contents:layout)
function BookInfoTab:hasPicture()
    return self:coverImage() ~= nil
end

-- The cover, fitted into its box, made once
function BookInfoTab:coverImage()
    if self.cover_bb == nil then
        self.cover_bb = false
        local ok, bb = pcall(function()
            return self.ui.document:getCoverPageImage()
        end)
        if ok and bb then
            local source_w, source_h = bb:getWidth(), bb:getHeight()
            local scale = math.min(self.cover.w / source_w, self.cover.h / source_h)
            self.cover_bb = RenderImage:scaleBlitBuffer(
                bb,
                math.floor(source_w * scale + 0.5),
                math.floor(source_h * scale + 0.5),
                true
            )
        end
    end
    return self.cover_bb or nil
end

function BookInfoTab:paintField(bb, block, offset_y)
    block.label:paintTo(bb, self.body.x + block.x, offset_y + block.y)
    local value_y = offset_y + block.value_y
    block.value:paintTo(bb, self.body.x + block.x, value_y)
    if block.link then
        -- Underlined, line by line, then the folder after the last line
        local line_h = block.value.line_height_px
        local last_w = 0
        for i, line in ipairs(block.value.vertical_string_list or {}) do
            local lw = line.width or 0
            local uy = value_y + i * line_h - math.max(1, math.floor(line_h / 8))
            Draw.fill(bb, self.body.x + block.x, uy, lw, Theme.line, Theme.BLACK)
            last_w = lw
        end
        local lines = #(block.value.vertical_string_list or {})
        local icon = Theme.icon_size
        self.folder = Geom:new {
            x = self.body.x + block.x + last_w + dp(4),
            y = value_y + math.max(0, lines - 1) * line_h + math.floor((line_h - icon) / 2),
            w = icon,
            h = icon,
        }
        Draw.icon(
            bb,
            "folder_open",
            Geom:new {
                x = self.folder.x - math.floor(icon / 4),
                y = self.folder.y,
                w = icon,
                h = icon,
            }
        )
        self.path_rect = Geom:new {
            x = self.body.x + block.x,
            y = value_y,
            w = block.w,
            h = math.max(1, lines) * line_h,
        }
    end
    if not block.no_line then
        Draw.dottedLine(bb, self.body.x + block.x, offset_y + block.line_y, block.w, Theme.BLACK)
    end
end

function BookInfoTab:paintCells(bb, block, offset_y)
    local x, y = self.body.x + block.x, offset_y + block.y
    Draw.dottedLine(bb, x, y, block.w, Theme.BLACK)
    Draw.dottedLine(bb, x, y + block.h - Theme.line, block.w, Theme.BLACK)
    local cell_w = math.floor(block.w / #block.cells)
    local face = Theme.face("body")
    local line_h = Theme.lineHeight("body")
    for i, cell in ipairs(block.cells) do
        local cell_x = x + (i - 1) * cell_w
        if i > 1 then
            Draw.dottedLineDown(bb, cell_x, y + dp(13), block.h - 2 * dp(13), Theme.BLACK)
        end
        local text_y = y + math.floor((block.h - 2 * line_h - dp(8)) / 2)
        local text_w = cell_w - 2 * dp(11)
        Draw.text(
            bb,
            cell[1]:upper(),
            face,
            Geom:new { x = cell_x + dp(11), y = text_y, w = text_w, h = line_h },
            "left",
            GREY
        )
        Draw.text(
            bb,
            cell[2],
            face,
            Geom:new { x = cell_x + dp(11), y = text_y + line_h + dp(8), w = text_w, h = line_h },
            "left"
        )
    end
end

function BookInfoTab:paintButton(bb)
    local body = self.body
    local button_h = fd(105)
    local w = dp(384)
    local rect = Geom:new {
        x = body.x + math.floor((body.w - w) / 2),
        y = body.y + body.h - button_h,
        w = w,
        h = button_h,
    }
    self.button = rect
    local pressed = self.pressed == "action"
    Draw.topRoundedBox(bb, rect, dp(6), Theme.BLACK, pressed and Theme.BLACK or Theme.WHITE)
    local text = _("Choose action"):upper()
    local face = Theme.face("body")
    local arrow = Icons.widget(pressed and "arrow_up_inv" or "arrow_up")
    local arrow_w = arrow and arrow:getSize().w or 0
    local text_w = Draw.textWidth(text, face)
    local total = text_w + dp(8) + arrow_w
    local text_x = rect.x + math.floor((rect.w - total) / 2)
    Draw.text(
        bb,
        text,
        face,
        Geom:new { x = text_x, y = rect.y, w = text_w, h = button_h },
        "left",
        pressed and Theme.WHITE or Theme.BLACK
    )
    if arrow then
        local s = arrow:getSize()
        arrow:paintTo(bb, text_x + text_w + dp(8), rect.y + math.floor((button_h - s.h) / 2))
    end
end

function BookInfoTab:paintTo(bb)
    local body = self.body
    Draw.fill(bb, body.x, body.y, body.w, body.h, Theme.WHITE)
    local offset_y = body.y - self.scroll.offset

    -- The cover, with a thin frame
    local cover_box = self.cover
    local cover = self:coverImage()
    if cover then
        local image_w, image_h = cover:getWidth(), cover:getHeight()
        local cover_x, cover_y =
            body.x + cover_box.x + math.floor((cover_box.w - image_w) / 2), offset_y + cover_box.y
        -- Its own colours in night mode too, as KOReader shows pictures (ImageWidget's
        -- original_in_nightmode): the raw pixels, not inverted with the screen
        Draw.copyRaw(bb, cover, cover_x, cover_y, 0, 0, image_w, image_h)
        bb:paintBorder(cover_x, cover_y, image_w, image_h, Theme.line, Theme.BLACK)
    else
        bb:paintBorder(
            body.x + cover_box.x,
            offset_y + cover_box.y,
            cover_box.w,
            cover_box.h,
            Theme.line,
            Theme.BLACK
        )
    end

    local heart = Geom:new {
        x = body.x + self.heart.x,
        y = offset_y + self.heart.y,
        w = self.heart.w,
        h = self.heart.h,
    }
    self.heart_rect = heart
    Draw.icon(bb, self:isFavorite() and "sort_by_favorite_painted" or "sort_by_favorite", heart)

    for _index, block in ipairs(self.blocks) do
        if block.kind == "field" then
            self:paintField(bb, block, offset_y)
        else
            self:paintCells(bb, block, offset_y)
        end
    end

    self:paintPager(bb, self.content_h)
    self:paintButton(bb)
    self:layoutTargets()
end

-- What a tap takes, as painted (the rects follow the scroll), in the order they're tried:
-- CHOOSE ACTION, then what shows no press, as the firmware's: the heart and the file name
-- (its text, then its folder icon). The page buttons come between, in controlAt.
function BookInfoTab:layoutTargets()
    local function plain(rect, action)
        return rect and { rect = rect, plain = true, action = action }
    end
    local targets = {}
    local function add(t)
        table.insert(targets, t)
    end
    if self.button then
        add {
            id = "action",
            rect = self.button,
            action = function()
                self:chooseAction()
            end,
        }
    end
    add(plain(self.heart_rect, function()
        self:toggleFavorite()
        self.screen:redraw(self.heart_rect)
    end))
    -- The file in KOReader's file browser, as the firmware's folder opens its library
    -- (as KOReader's own Home does: the reader closed, then the browser on the file)
    local function openFile()
        local screen, ui, file = self.screen, self.ui, self.d.file
        screen:onClose()
        ui:onClose()
        ui:showFileManager(file)
    end
    add(plain(self.path_rect, openFile))
    add(plain(self.folder, openFile))
    self.targets = targets
end

-- CHOOSE ACTION's menu: in the firmware's reader, only Add to Collection. It's KOReader's
-- collections, through the same "Collections…" its file browser offers, so adding and
-- removing work as they do there; the heart is redrawn after, favorites being one of them.
function BookInfoTab:chooseAction()
    local collections = self.ui.collections
    local file = self.d.file
    -- The button unpressed on screen first: the menu fades what's on the screen as it opens
    self.screen:redraw(self.button)
    UIManager:forceRePaint()
    Choice:new({
        area = self.body,
        choices = { { text = _("Add to Collection"), icon = "book_card_addshelf" } },
        on_choose = function()
            if not collections or not collections.genAddToCollectionButton then return end
            local button = collections:genAddToCollectionButton(file, nil, function()
                self.screen:redraw(self.body)
            end)
            button.callback()
        end,
    }):show()
end

--- The control under pos (Overlay.control), if any: CHOOSE ACTION or a page button.
function BookInfoTab:controlAt(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return nil end
    return Overlay.controlAt(self, pos) or self:pagerAt(pos)
end

-- A tap on what shows no press (the heart, the file name), once controlAt has had its say
function BookInfoTab:onTap(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return end
    local t = self:targetAt(pos)
    if t and t.plain then t.action(pos) end
end

return BookInfoTab
