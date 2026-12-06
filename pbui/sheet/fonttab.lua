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
    local button_x = list_w + dp(10)
    local button_w = body.w - dp(10) - button_x
    local button_h, gap = dp(57), dp(5)
    local total = #WEIGHTS * button_h + (#WEIGHTS - 1) * gap
    local y = body.y + math.floor((body.h - total) / 2)
    self.weights = {}
    for i, weight in ipairs(WEIGHTS) do
        self.weights[i] = {
            id = weight.id,
            text = weight.text,
            disabled = weight.disabled,
            rect = Geom:new { x = button_x, y = y, w = button_w, h = button_h },
        }
        y = y + button_h + gap
    end
    self:layoutTargets()
end

-- The weights' buttons are what a tap takes beside the rows (controlAt), the one in use
-- and the greyed out Italic not; a weight shows chosen (self.chosen_weight) while pressed
function FontTab:layoutTargets()
    self.targets = {}
    for _i, button in ipairs(self.weights) do
        if not button.disabled then
            table.insert(self.targets, {
                id = button.id,
                field = "chosen_weight",
                rect = button.rect,
                enabled = function()
                    return button.id ~= Options.weight(self.ui)
                end,
                action = function()
                    Options.setWeight(self.ui, button.id)
                    self.sheet:redraw(self.body)
                end,
            })
        end
    end
end

-- Rows cut off at the top of the list run up under the tabs, which the sheet draws after

function FontTab:rows()
    local rows = {}
    local list_rect = self.list
    local offset = self.scroll.offset
    for i = math.floor(offset / self.row_h) + 1, #self.fonts do
        local y = list_rect.y + (i - 1) * self.row_h - offset
        if y >= list_rect.y + list_rect.h then break end
        table.insert(rows, {
            font = self.fonts[i],
            rect = Geom:new { x = list_rect.x, y = y, w = list_rect.w, h = self.row_h },
        })
    end
    return rows
end

function FontTab:paintList(bb)
    local list_rect = self.list
    Draw.fill(bb, list_rect.x, list_rect.y, list_rect.w, list_rect.h, Theme.WHITE)
    local current = self.chosen or Options.font(self.ui)
    local icon = Theme.icon_size
    local points = Theme.font_size.body
    for _index, row in ipairs(self:rows()) do
        local row_rect = row.rect
        local font = row.font
        local radio = Geom:new { x = row_rect.x + dp(20), y = row_rect.y, w = icon, h = row_rect.h }
        Draw.icon(bb, font.name == current and "radiobtn_checked" or "radiobtn", radio)
        local face = font.file and Theme.faceFile(font.file, points, font.index)
            or Theme.face("body")
        local text_x = radio.x + icon + dp(5)
        local name = font.name
        if font.file and font.index then
            name = FontList:getLocalizedFontName(font.file, font.index) or font.name
        end
        Draw.text(
            bb,
            name,
            face,
            Geom:new {
                x = text_x,
                y = row_rect.y,
                w = row_rect.x + row_rect.w - dp(20) - text_x,
                h = row_rect.h,
            },
            "left"
        )
        local line_y = row_rect.y + row_rect.h - 1
        if line_y < list_rect.y + list_rect.h then
            Draw.fill(bb, row_rect.x + dp(20), line_y, row_rect.w - dp(40), Theme.line, Theme.BLACK)
        end
    end
    self.scroll:paintBar(bb)
    -- The line between the list and the weights
    Draw.fill(bb, list_rect.x + list_rect.w, list_rect.y, Theme.line, list_rect.h, Theme.BLACK)
end

function FontTab:paintWeights(bb)
    local weight = self.chosen_weight or Options.weight(self.ui)
    local faces = {
        regular = Theme.face("body"),
        italic = Theme.faceFile(Theme.font_italic, Theme.font_size.body),
        bold = Theme.face("body", true),
    }
    for _index, button in ipairs(self.weights) do
        local button_rect = button.rect
        if button.id == weight then
            Draw.fill(bb, button_rect.x, button_rect.y, button_rect.w, button_rect.h, Theme.BLACK)
            Draw.text(bb, button.text, faces[button.id], button_rect, nil, Theme.WHITE)
        else
            Draw.fill(bb, button_rect.x, button_rect.y, button_rect.w, button_rect.h, Theme.WHITE)
            bb:paintBorder(
                button_rect.x,
                button_rect.y,
                button_rect.w,
                button_rect.h,
                Theme.line,
                Theme.BLACK
            )
            Draw.text(
                bb,
                button.text,
                faces[button.id],
                button_rect,
                nil,
                button.disabled and Theme.GREY or Theme.BLACK
            )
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
