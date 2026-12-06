--[[--
The firmware's screen for choosing which senses to save to the notes
(TranslationSelectionPanel.qml, TranslationView.qml in its selection mode), for GCIDE's
definitions (gcide.lua), in the dictionary panel's frame (dictpanel.lua):

- The header: a select-all box (when there's more than one sense) pixelsFromDesign(40) in,
  16 before the title, "Select definitions to save to your notes (n)" in BodyBold, and
  done in the exit cell, which saves those chosen.
- The body, at the panel's definition size: each part of speech in grey italics (#606060),
  then its senses, each with its box (marginless_checkbox_square_on/off), the text 22
  after it; parts of speech pixelsFromDesign(16) apart. A tap on a sense ticks or unticks
  it. The first sense starts ticked.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local Screen = Device.screen
local T = require("ffi/util").template
local _ = require("gettext")

local DictPanel = require("pbui/dict/dictpanel")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local fd = Theme.fromDesign

local DefSelect = DictPanel:extend {
    name = "pbui_def_select",
    -- { { pos = "Noun", senses = { text, ... } }, ... }, from Gcide.parse
    groups = nil,
    -- Called with the chosen { { pos = ..., text = ... }, ... } when done
    on_done = nil,
}

local GREY = Blitbuffer.Color8(0x60)

function DefSelect:init()
    self.items = {}
    for _index, g in ipairs(self.groups) do
        for _index, s in ipairs(g.senses) do
            table.insert(self.items, { pos = g.pos, text = s, selected = #self.items == 0 })
        end
    end
    DictPanel.init(self)
end

function DefSelect:selectedCount()
    local n = 0
    for _index, it in ipairs(self.items) do
        if it.selected then n = n + 1 end
    end
    return n
end

function DefSelect:layoutHeader()
    self.buttons = {}
    self:addExit("done", "done", "done_inv")
    local x = fd(40)
    if #self.items > 1 then
        local all = self:selectedCount() == #self.items
        local name = all and "marginless_checkbox_square_on" or "marginless_checkbox_square_off"
        local size = Icons.size(name)
        local button = self:addButton("all", name, "marginless_checkbox_square_on_inv", x, size.w)
        button.rect.y = self.header.y + math.floor((self.header.h - size.h) / 2)
        button.rect.h = size.h
        x = x + size.w + fd(16)
    else
        x = Theme.dp(14)
    end
    self.title_rect =
        Geom:new { x = x, y = self.header.y, w = self.exit_line.x - fd(16) - x, h = self.header.h }
end

function DefSelect:paintHeader(bb)
    local title = _("Select definitions to save to your notes")
    if #self.items > 1 then title = T("%1\u{00A0}(%2)", title, self:selectedCount()) end
    Draw.text(bb, title, Theme.face("body", true), self.title_rect, "left")
    self:paintButtons(bb)
end

function DefSelect:renderContent()
    local keep = self.content and self.scroll.offset
    if self.content then
        self.content:free()
        self.content = nil
    end
    local content_w = self.body.w - 2 * self.pad_h
    local face = Theme.facePoints(self.font_pt)
    local italic = Theme.faceFile(Theme.font_italic, self.font_pt)
    local box = Icons.size("marginless_checkbox_square_on")
    local text_x = box.w + fd(22)
    -- Laid out first, to size the buffer
    local parts = {}
    local y = 0
    local last_pos
    for _index, item in ipairs(self.items) do
        if item.pos ~= last_pos then
            if last_pos then y = y + fd(16) end
            local head = TextBoxWidget:new {
                text = item.pos,
                face = italic,
                width = content_w,
                fgcolor = GREY,
            }
            table.insert(parts, { widget = head, x = 0, y = y })
            y = y + head:getSize().h
            last_pos = item.pos
        end
        local text_box =
            TextBoxWidget:new { text = item.text, face = face, width = content_w - text_x }
        local text_h = text_box:getSize().h
        local line_h = text_box.line_height_px or face.size
        local h = math.max(text_h, box.h)
        -- The box against the first line, or centred on a single line
        local box_y = text_h > box.h and y + math.max(0, math.floor((line_h - box.h) / 2))
            or y + math.floor((h - box.h) / 2)
        table.insert(parts, { widget = text_box, x = text_x, y = y + math.floor((h - text_h) / 2) })
        table.insert(parts, {
            icon = item.selected and "marginless_checkbox_square_on"
                or "marginless_checkbox_square_off",
            x = 0,
            y = box_y,
            w = box.w,
            h = box.h,
        })
        item.y, item.h = y, h
        y = y + h
    end
    local bb = Draw.buffer(content_w, math.max(1, y), Screen.bb)
    bb:fill(Blitbuffer.COLOR_WHITE)
    for _index, part in ipairs(parts) do
        if part.widget then
            part.widget:paintTo(bb, part.x, part.y)
            part.widget:free()
        else
            Draw.icon(bb, part.icon, Geom:new { x = part.x, y = part.y, w = part.w, h = part.h })
        end
    end
    self.content = bb
    self.scroll.offset = keep and self.scroll:clamp(keep) or 0
end

-- A sense under the tap: ticked or unticked
function DefSelect:onBodyTap(pos)
    local content_y = pos.y - self.body.y - self.pad_v + self.scroll.offset
    for _index, item in ipairs(self.items) do
        if item.y and content_y >= item.y and content_y < item.y + item.h then
            item.selected = not item.selected
            self:refreshAll()
            return
        end
    end
end

function DefSelect:refreshAll()
    self:relayoutHeader()
    self:renderContent()
    self:redraw(self.panel)
end

function DefSelect:onButton(button)
    if button.action == "all" then
        local all = self:selectedCount() == #self.items
        for _index, it in ipairs(self.items) do
            it.selected = not all
        end
        self:refreshAll()
    elseif button.action == "done" then
        local chosen = {}
        for _index, it in ipairs(self.items) do
            if it.selected then table.insert(chosen, { pos = it.pos, text = it.text }) end
        end
        self:onClose()
        if #chosen > 0 and self.on_done then self.on_done(chosen) end
    end
end

return DefSelect
