--[[--
The Settings sheet's Font tab: the fonts in a list with radio buttons, each name in its own
font, and Regular, Italic and Bold beside it.

Layout from the firmware's FontSettingsViewPortrait.qml. The list takes 70% of the width
and scrolls with the finger, in black and white while it moves, as the firmware's flicks
do; a quick flick carries it on a little further. KOReader can't set a whole book in italic, so
Italic is greyed out, as the firmware does for fonts without one; Bold is KOReader's font
weight.
]]

local Geom = require("ui/geometry")
local FontList = require("fontlist")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local A2 = require("pbui/a2")
local Draw = require("pbui/draw")
local Options = require("pbui/options")
local Theme = require("pbui/theme")

local dp = Theme.dp
local hit = require("pbui/sheet").hit

-- The shortest time between redraws while the list is dragged (seconds)
local DRAG_INTERVAL = 0.05
-- How much further than the finger a quick flick carries the list
local FLICK = 2

local FontTab = {}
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
    if not self.fonts then
        self.fonts = Options.fonts(self.ui)
        self.offset = nil
    end
    local list_w = math.floor(body.w * 0.7)
    self.list = Geom:new{ x = 0, y = body.y, w = list_w, h = body.h }
    self.row_h = dp(54)
    self.per_page = math.max(1, math.floor(self.list.h / self.row_h))

    -- How far the list is scrolled, in pixels. It starts with the book's font at the top.
    if not self.offset then
        local current = Options.font(self.ui)
        self.offset = 0
        for i, f in ipairs(self.fonts) do
            if f.name == current then self.offset = (i - 1) * self.row_h end
        end
    end
    self.offset = self:clamp(self.offset)

    -- The weights, a column centred beside the list
    local bx = list_w + dp(10)
    local bw = body.w - dp(10) - bx
    local bh, gap = dp(57), dp(5)
    local total = #WEIGHTS * bh + (#WEIGHTS - 1) * gap
    local y = body.y + math.floor((body.h - total) / 2)
    self.weights = {}
    for i, wt in ipairs(WEIGHTS) do
        self.weights[i] = { id = wt.id, text = wt.text, disabled = wt.disabled,
            rect = Geom:new{ x = bx, y = y, w = bw, h = bh } }
        y = y + bh + gap
    end
end

function FontTab:maxOffset()
    -- The last font at the bottom of the list
    return math.max(0, #self.fonts * self.row_h - self.list.h)
end

function FontTab:clamp(offset)
    return math.max(0, math.min(self:maxOffset(), math.floor(offset + 0.5)))
end

-- Painting ------------------------------------------------------------------------------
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
    for i = math.floor(self.offset / self.row_h) + 1, #self.fonts do
        local y = l.y + (i - 1) * self.row_h - self.offset
        if y >= l.y + l.h then break end
        table.insert(rows, { font = self.fonts[i], rect = Geom:new{ x = l.x, y = y, w = l.w, h = self.row_h } })
    end
    return rows
end

function FontTab:paintList(bb)
    local l = self.list
    bb:paintRect(l.x, l.y, l.w, l.h, Theme.WHITE)
    local current = self.chosen or Options.font(self.ui)
    local icon = Theme.icon_size
    local pt = Theme.font_size.body
    for _, row in ipairs(self:rows()) do
        local r = row.rect
        local f = row.font
        local radio = Geom:new{ x = r.x + dp(20), y = r.y, w = icon, h = r.h }
        Draw.icon(bb, f.name == current and "radiobtn_checked" or "radiobtn", radio)
        local face = f.file and Theme.face_file(f.file, pt, f.index) or Theme.face("body")
        local tx = radio.x + icon + dp(5)
        Draw.text(bb, displayName(f), face, Geom:new{ x = tx, y = r.y, w = r.x + r.w - dp(20) - tx, h = r.h }, "left")
        local line_y = r.y + r.h - 1
        if line_y < l.y + l.h then
            bb:paintRect(r.x + dp(20), line_y, r.w - dp(40), Theme.line, Theme.BLACK)
        end
    end
    -- Where the list is: a short thick bar at its right edge
    if #self.fonts > self.per_page then
        local bar_w = dp(4)
        local shown = l.h / (#self.fonts * self.row_h)
        local bar_h = math.max(dp(20), math.floor(l.h * shown))
        local max = self:maxOffset()
        local bar_y = l.y + dp(4) + (max > 0 and math.floor((l.h - dp(8) - bar_h) * self.offset / max) or 0)
        bb:paintRoundedRect(l.x + l.w - dp(4) - bar_w, bar_y, bar_w, bar_h, Theme.BLACK, math.floor(bar_w / 2))
    end
    -- The line between the list and the weights
    bb:paintRect(l.x + l.w, l.y, Theme.line, l.h, Theme.BLACK)
end

function FontTab:paintWeights(bb)
    local weight = self.chosen_weight or Options.weight(self.ui)
    local faces = {
        regular = Theme.face("body"),
        italic = Theme.face_file(Theme.font_italic, Theme.font_size.body),
        bold = Theme.face("body", true),
    }
    for _, b in ipairs(self.weights) do
        local r = b.rect
        if b.id == weight then
            bb:paintRect(r.x, r.y, r.w, r.h, Theme.BLACK)
            Draw.text(bb, b.text, faces[b.id], r, nil, Theme.WHITE)
        else
            bb:paintRect(r.x, r.y, r.w, r.h, Theme.WHITE)
            bb:paintBorder(r.x, r.y, r.w, r.h, Theme.line, Theme.BLACK)
            Draw.text(bb, b.text, faces[b.id], r, nil, b.disabled and Theme.GREY or Theme.BLACK)
        end
    end
end

function FontTab:paintTo(bb)
    self:paintList(bb)
    self:paintWeights(bb)
end

-- Gestures ------------------------------------------------------------------------------

function FontTab:scrollTo(offset, mode)
    offset = self:clamp(offset)
    if offset == self.offset and mode ~= "ui" then return end
    self.offset = offset
    self.sheet:redraw(self.list, mode)
end

-- While dragged, the list moves with the finger; it's redrawn at most every
-- DRAG_INTERVAL, at the latest position, in black and white
function FontTab:onPan(ges)
    if not self.drag then
        if not hit(self.list, ges.start_pos or ges.pos) then return end
        self.drag = { from = self.offset }
        A2.begin()
    end
    local offset = self:clamp(self.drag.from - (ges.relative and ges.relative.y or 0))
    if offset == self.offset then return end
    self.offset = offset
    if not self.drag_scheduled then
        self.drag_scheduled = true
        self.drawDragLater = self.drawDragLater or function()
            self.drag_scheduled = false
            if self.drag then self.sheet:redraw(self.list, "a2") end
        end
        UIManager:scheduleIn(DRAG_INTERVAL, self.drawDragLater)
    end
end

function FontTab:cancel()
    if self.drag_scheduled then
        UIManager:unschedule(self.drawDragLater)
        self.drag_scheduled = false
    end
    self.drag = nil
    A2.finish()
end

-- Let go: drawn properly where it stopped
function FontTab:onPanRelease()
    if not self.drag then return end
    self:cancel()
    self:scrollTo(self.offset, "ui")
end

-- A quick flick, perhaps after some pans: on past the finger
function FontTab:onSwipe(ges)
    local from = self.drag and self.drag.from or self.offset
    if not self.drag and not hit(self.list, ges.pos) then return end
    self:cancel()
    if ges.direction ~= "north" and ges.direction ~= "south" then
        return self:scrollTo(self.offset, "ui")
    end
    local dy = ges.end_pos and (ges.end_pos.y - ges.pos.y)
        or (ges.direction == "north" and -1 or 1) * (ges.distance or self.list.h)
    self:scrollTo(from - FLICK * dy, "ui")
end

function FontTab:onTap(pos)
    for _, row in ipairs(self:rows()) do
        if hit(row.rect, pos) and hit(self.list, pos) and not self.drag then
            local name = row.font.name
            if name == Options.font(self.ui) then return end
            -- The radio button first, then the book in its new font
            self.chosen = name
            self.sheet:press(self.list, function()
                self.chosen = nil
                Options.setFont(self.ui, name)
                self.sheet:redraw(self.list)
            end)
            return
        end
    end
    for _, b in ipairs(self.weights) do
        if hit(b.rect, pos) then
            if b.disabled or b.id == Options.weight(self.ui) then return end
            self.chosen_weight = b.id
            self.sheet:press(b.rect, function()
                self.chosen_weight = nil
                Options.setWeight(self.ui, b.id)
                self.sheet:redraw(self.body)
            end)
            return
        end
    end
end

return FontTab
