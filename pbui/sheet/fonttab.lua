--[[--
The Settings sheet's Font tab: the fonts in a list with radio buttons, each name in its own
font, and Regular, Italic and Bold beside it.

Layout from the firmware's FontSettingsViewPortrait.qml. The list takes 70% of the width
and scrolls with the finger (see dragscroll.lua). KOReader can't set a whole book in italic, so
Italic is greyed out, as the firmware does for fonts without one; Bold is KOReader's font
weight.
]]

local FontList = require("fontlist")
local Geom = require("ui/geometry")
local _ = require("gettext")

local DragScroll = require("pbui/widgets/dragscroll")
local Draw = require("pbui/base/draw")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local ScrollList = require("pbui/widgets/scrolllist")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local FontTab = Overlay.withTargets(ScrollList.into {})
FontTab.__index = FontTab

local WEIGHTS = {
    { id = "regular", text = _("Regular") },
    { id = "italic", text = _("Italic"), disabled = true },
    { id = "bold", text = _("Bold") },
}

function FontTab:new(ui)
    return setmetatable({
        id = "font",
        icon = "ci_font_settings",
        label = _("Font"),
        ui = ui,
    }, self)
end

function FontTab:layout(body)
    self.body = body
    if not self.fonts then self.fonts = Options.fonts(self.ui) end
    local list_w = math.floor(body.w * 0.7)
    self.list = Geom:new { x = 0, y = body.y, w = list_w, h = body.h }
    self.row_h = dp(54)

    -- It starts with the book's font at the top
    if not self.scroll then
        self.scroll = DragScroll:new {
            area = function()
                return self.list
            end,
            height = function()
                return #self.fonts * self.row_h
            end,
            redraw = function(mode)
                self.sheet:redraw(self.list, mode)
            end,
        }
        local current = Options.font(self.ui)
        for i, f in ipairs(self.fonts) do
            if f.name == current then self.scroll.offset = (i - 1) * self.row_h end
        end
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)

    -- The weights, a column centred beside the list
    local bx = list_w + dp(10)
    local bw = body.w - dp(10) - bx
    local bh, gap = dp(57), dp(5)
    local total = #WEIGHTS * bh + (#WEIGHTS - 1) * gap
    local y = body.y + math.floor((body.h - total) / 2)
    self.weights = {}
    for i, wt in ipairs(WEIGHTS) do
        self.weights[i] = {
            id = wt.id,
            text = wt.text,
            disabled = wt.disabled,
            rect = Geom:new { x = bx, y = y, w = bw, h = bh },
        }
        y = y + bh + gap
    end
    self:layoutTargets()
end

-- The weights' buttons are what a tap takes beside the rows (controlAt), the one in use
-- and the greyed out Italic not; a weight shows chosen (self.chosen_weight) while pressed
function FontTab:layoutTargets()
    self.targets = {}
    for _i, b in ipairs(self.weights) do
        if not b.disabled then
            table.insert(self.targets, {
                id = b.id,
                field = "chosen_weight",
                rect = b.rect,
                enabled = function()
                    return b.id ~= Options.weight(self.ui)
                end,
                action = function()
                    Options.setWeight(self.ui, b.id)
                    self.sheet:redraw(self.body)
                end,
            })
        end
    end
end

-- Rows cut off at the top of the list run up under the tabs, which the sheet draws after

local function displayName(font)
    if font.file and font.index then
        return FontList:getLocalizedFontName(font.file, font.index) or font.name
    end
    return font.name
end

function FontTab:rows()
    local rows = {}
    local l = self.list
    local offset = self.scroll.offset
    for i = math.floor(offset / self.row_h) + 1, #self.fonts do
        local y = l.y + (i - 1) * self.row_h - offset
        if y >= l.y + l.h then break end
        table.insert(
            rows,
            { font = self.fonts[i], rect = Geom:new { x = l.x, y = y, w = l.w, h = self.row_h } }
        )
    end
    return rows
end

function FontTab:paintList(bb)
    local l = self.list
    Draw.fill(bb, l.x, l.y, l.w, l.h, Theme.WHITE)
    local current = self.chosen or Options.font(self.ui)
    local icon = Theme.icon_size
    local pt = Theme.font_size.body
    for _, row in ipairs(self:rows()) do
        local r = row.rect
        local f = row.font
        local radio = Geom:new { x = r.x + dp(20), y = r.y, w = icon, h = r.h }
        Draw.icon(bb, f.name == current and "radiobtn_checked" or "radiobtn", radio)
        local face = f.file and Theme.faceFile(f.file, pt, f.index) or Theme.face("body")
        local tx = radio.x + icon + dp(5)
        Draw.text(
            bb,
            displayName(f),
            face,
            Geom:new { x = tx, y = r.y, w = r.x + r.w - dp(20) - tx, h = r.h },
            "left"
        )
        local line_y = r.y + r.h - 1
        if line_y < l.y + l.h then
            Draw.fill(bb, r.x + dp(20), line_y, r.w - dp(40), Theme.line, Theme.BLACK)
        end
    end
    self.scroll:paintBar(bb)
    -- The line between the list and the weights
    Draw.fill(bb, l.x + l.w, l.y, Theme.line, l.h, Theme.BLACK)
end

function FontTab:paintWeights(bb)
    local weight = self.chosen_weight or Options.weight(self.ui)
    local faces = {
        regular = Theme.face("body"),
        italic = Theme.faceFile(Theme.font_italic, Theme.font_size.body),
        bold = Theme.face("body", true),
    }
    for _, b in ipairs(self.weights) do
        local r = b.rect
        if b.id == weight then
            Draw.fill(bb, r.x, r.y, r.w, r.h, Theme.BLACK)
            Draw.text(bb, b.text, faces[b.id], r, nil, Theme.WHITE)
        else
            Draw.fill(bb, r.x, r.y, r.w, r.h, Theme.WHITE)
            bb:paintBorder(r.x, r.y, r.w, r.h, Theme.line, Theme.BLACK)
            Draw.text(bb, b.text, faces[b.id], r, nil, b.disabled and Theme.GREY or Theme.BLACK)
        end
    end
end

function FontTab:paintTo(bb)
    self:paintList(bb)
    self:paintWeights(bb)
end

--- The control under pos (Overlay.control): a font's row, which shows chosen as the list's
--- radio button (self.chosen) and is tap only (a drag to scroll starts on one), or a weight.
--- Rows are where the list has scrolled to, so not targets.
function FontTab:controlAt(pos)
    if self.scroll.dragging then return Overlay.controlAt(self, pos) end
    for _i, row in ipairs(self:rows()) do
        if pos:intersectWith(row.rect) and pos:intersectWith(self.list) then
            local name = row.font.name
            if name == Options.font(self.ui) then return nil end
            -- The radio button first, then the book in its new font
            return Overlay.tapOnly(Overlay.control(self, "chosen", name, self.list, function()
                Options.setFont(self.ui, name)
                self.sheet:redraw(self.list)
            end))
        end
    end
    return Overlay.controlAt(self, pos)
end

return FontTab
