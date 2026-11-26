--[[--
The Settings sheet's Page tab: three line spacings, three margins, the Hyphenations switch,
and the font size, a slider between − and + with the size in points beside it.

Layout from the firmware's PageSettingsViewPortrait.qml and ResizablePushButton.qml. The
size changes when the slider is let go, as the firmware's does.
]]

local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local A2 = require("pbui/a2")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Options = require("pbui/options")
local Slider = require("pbui/slider")
local Theme = require("pbui/theme")

local dp = Theme.dp
local hit = require("pbui/sheet").hit

-- The shortest time between redraws while the slider is dragged (seconds)
local DRAG_INTERVAL = 0.05

local PageTab = {}
PageTab.__index = PageTab

local SPACINGS = { "large", "middle", "small" }
local MARGINS = { "small", "middle", "large" }

function PageTab:new(ui)
    return setmetatable({
        id = "page",
        icon = "ci_text_page_field",
        label = _("Page"),
        ui = ui,
    }, self)
end

local function iconSize(name)
    local icon = Icons.widget(name)
    if icon then return icon:getSize() end
    return Geom:new{ w = Theme.icon_size, h = Theme.icon_size }
end

function PageTab:layout(body)
    self.body = body
    local w = body.w

    -- The chosen button's frame, half its width each side of the icon (an even number)
    local border = dp(3)
    border = border + border % 2
    self.border = border
    local icon = iconSize("bp_line_large")
    local bw, bh = icon.w + border, icon.h + border

    -- Hyphenations, against the right edge
    local switch = iconSize("switch_on")
    local face = Theme.face("body")
    self.hyph_text = _("Hyphenations")
    local text_w = math.min(dp(180), Draw.textWidth(self.hyph_text, face))
    local gap = math.floor(dp(17) / 2)
    local buttons_y = body.y + dp(53)
    local cy = buttons_y + math.floor(bh / 2)
    self.switch_rect = Geom:new{ x = w - dp(20) - switch.w, y = cy - math.floor(switch.h / 2), w = switch.w, h = switch.h }
    self.hyph_text_rect = Geom:new{ x = self.switch_rect.x - gap - text_w, y = buttons_y, w = text_w, h = bh }
    self.hyph_rect = Geom:new{
        x = self.hyph_text_rect.x, y = buttons_y,
        w = self.switch_rect.x + self.switch_rect.w - self.hyph_text_rect.x, h = bh,
    }

    -- The buttons share what's left, up to dp(10) between them
    local left = dp(15)
    local group_gap = dp(24)
    local spare = self.hyph_rect.x - 6 * bw - left - group_gap
    local spacing = math.max(0, math.min(dp(10), math.floor(spare / 4 + 0.5)))
    if spare < 0 then
        left = math.floor(left / 2)
        group_gap = math.floor(group_gap / 2)
    end
    self.buttons = {}
    local x = left
    for i, name in ipairs(SPACINGS) do
        table.insert(self.buttons, { kind = "spacing", value = name, icon = "bp_line_" .. name,
            rect = Geom:new{ x = x, y = buttons_y, w = bw, h = bh } })
        x = x + bw + (i < 3 and spacing or 0)
    end
    x = x + group_gap
    for i, name in ipairs(MARGINS) do
        table.insert(self.buttons, { kind = "margins", value = name, icon = "bp_padding_" .. name,
            rect = Geom:new{ x = x, y = buttons_y, w = bw, h = bh } })
        x = x + bw + (i < 3 and spacing or 0)
    end

    -- The font size along the bottom: −, the slider, + and the size
    local step = iconSize("minus")
    local row_y = body.y + body.h - dp(16) - step.h
    self.size_row = Geom:new{ x = 0, y = row_y, w = w, h = step.h }
    self.minus_rect = Geom:new{ x = dp(10), y = row_y, w = step.w, h = step.h }
    self.points_rect = Geom:new{ x = w - dp(10) - dp(10) - dp(100), y = row_y, w = dp(100), h = step.h }
    self.plus_rect = Geom:new{ x = self.points_rect.x - step.w, y = row_y, w = step.w, h = step.h }
    self.slider = Slider:new{ pointer = "fw2_slider_icon", dot = dp(4), thin = 1, rect = Geom:new{} }
    local ph = self.slider.pointer_size.h
    local sx = self.minus_rect.x + self.minus_rect.w + dp(5)
    self.slider.rect = Geom:new{
        x = sx, y = row_y + math.floor((step.h - ph) / 2),
        w = self.plus_rect.x - dp(5) - sx, h = ph,
    }
end

-- Painting ------------------------------------------------------------------------------

-- Pending choices show before the book is laid out again with them
function PageTab:chosen(button)
    local pending = self.pending and self.pending[button.kind]
    if pending then return pending == button.value end
    if button.kind == "spacing" then return Options.lineSpacing(self.ui) == button.value end
    return Options.margins(self.ui) == button.value
end

function PageTab:hyphenation()
    local pending = self.pending and self.pending.hyphenation
    if pending ~= nil then return pending end
    return Options.hyphenation(self.ui)
end

-- The control's new look first, then the change, which takes a while
function PageTab:apply(kind, value, rect, action)
    self.pending = { [kind] = value }
    self.sheet:press(rect, function()
        action()
        self.pending = nil
        self.sheet:redraw(rect)
    end)
end

function PageTab:points()
    return self.drag_points or Options.fontPoints(self.ui)
end

local function fraction(pt)
    return (pt - Options.MIN_POINTS) / (Options.MAX_POINTS - Options.MIN_POINTS)
end

function PageTab:paintSize(bb)
    local r = self.size_row
    Draw.fill(bb, r.x, r.y, r.w, r.h, Theme.WHITE)
    Draw.icon(bb, self.pressed == "minus" and "minus_inv" or "minus", self.minus_rect)
    Draw.icon(bb, self.pressed == "plus" and "plus_inv" or "plus", self.plus_rect)
    local pt = self:points()
    self.slider:paintTo(bb, fraction(pt), self.drag_x)
    Draw.text(bb, string.format("%d pt", pt), Theme.face("body"), self.points_rect)
end

function PageTab:paintTo(bb)
    local half = math.floor(self.border / 2)
    for _, b in ipairs(self.buttons) do
        local r = b.rect
        Draw.icon(bb, b.icon, r)
        if self:chosen(b) then
            bb:paintBorder(r.x, r.y, r.w, r.h, half, Theme.BLACK)
        end
    end
    Draw.text(bb, self.hyph_text, Theme.face("body"), self.hyph_text_rect, "right")
    Draw.icon(bb, self:hyphenation() and "switch_on" or "switch_off", self.switch_rect)
    self:paintSize(bb)
end

-- Gestures ------------------------------------------------------------------------------

-- The slider's row is easier to hit than its pointer
function PageTab:inSlider(pos)
    local r = self.slider.rect
    return pos.x >= r.x and pos.x < r.x + r.w and pos.y >= self.size_row.y and pos.y < self.size_row.y + self.size_row.h
end

function PageTab:pointsAt(x)
    local f = self.slider:fractionAt(x)
    return math.floor(Options.MIN_POINTS + f * (Options.MAX_POINTS - Options.MIN_POINTS) + 0.5)
end

function PageTab:setPoints(pt)
    pt = math.max(Options.MIN_POINTS, math.min(Options.MAX_POINTS, pt))
    if pt == Options.fontPoints(self.ui) then
        self.sheet:redraw(self.size_row)
        return
    end
    self.drag_points = pt
    self.sheet:press(self.size_row, function()
        self.drag_points = nil
        Options.setFontPoints(self.ui, pt)
        self.sheet:redraw(self.size_row)
    end)
end

function PageTab:onTap(pos)
    local sheet = self.sheet
    for _, b in ipairs(self.buttons) do
        if hit(b.rect, pos) then
            if self.pending or self:chosen(b) then return end
            local set = b.kind == "spacing" and Options.setLineSpacing or Options.setMargins
            local row = Geom:new{ x = 0, y = b.rect.y, w = self.hyph_rect.x, h = b.rect.h }
            self:apply(b.kind, b.value, row, function() set(self.ui, b.value) end)
            return
        end
    end
    if hit(self.hyph_rect, pos) then
        if self.pending then return end
        local on = not Options.hyphenation(self.ui)
        self:apply("hyphenation", on, self.hyph_rect, function() Options.setHyphenation(self.ui, on) end)
        return
    end
    if hit(self.minus_rect, pos) or hit(self.plus_rect, pos) then
        local which = hit(self.minus_rect, pos) and "minus" or "plus"
        local pt = Options.fontPoints(self.ui) + (which == "minus" and -1 or 1)
        self.pressed = which
        sheet:press(self.size_row, function()
            self.pressed = nil
            if pt >= Options.MIN_POINTS and pt <= Options.MAX_POINTS then
                Options.setFontPoints(self.ui, pt)
            end
            sheet:redraw(self.size_row)
        end)
        return
    end
    if self:inSlider(pos) then
        self:setPoints(self:pointsAt(pos.x))
    end
end

function PageTab:onPan(ges)
    if not self.drag_x and not self:inSlider(ges.pos) then return end
    local x0, x1 = self.slider:ends()
    local x = math.max(x0, math.min(x1, math.floor(ges.pos.x + 0.5)))
    if x == self.drag_x then return end
    local first = self.drag_x == nil
    self.drag_x = x
    self.drag_points = self:pointsAt(x)
    -- Redrawn at most every DRAG_INTERVAL, at the latest position, in black and white
    if first then
        A2.begin()
        self.sheet:redraw(self.size_row, "ui")
    elseif not self.drag_scheduled then
        self.drag_scheduled = true
        self.drawDragLater = self.drawDragLater or function()
            self.drag_scheduled = false
            if self.drag_x then self.sheet:redraw(self.size_row, "a2") end
        end
        UIManager:scheduleIn(DRAG_INTERVAL, self.drawDragLater)
    end
end

function PageTab:cancel()
    if self.drag_scheduled then
        UIManager:unschedule(self.drawDragLater)
        self.drag_scheduled = false
    end
    self.drag_x, self.drag_points = nil, nil
    A2.finish()
end

function PageTab:endDrag(x)
    self:cancel()
    self:setPoints(self:pointsAt(x))
end

function PageTab:onPanRelease(ges)
    if self.drag_x then self:endDrag(ges.pos.x) end
end

-- A quick drag ends as a swipe, whose pos is where it started
function PageTab:onSwipe(ges)
    if self.drag_x or self:inSlider(ges.pos) then
        self:endDrag((ges.end_pos or ges.pos).x)
    end
end

return PageTab
