--[[--
The Settings sheet's Page tab: three line spacings, three margins, the Hyphenations switch,
and the font size, a slider between − and + with the size in points beside it.

Layout from the firmware's PageSettingsViewPortrait.qml and ResizablePushButton.qml. The
size changes when the slider is let go, as the firmware's does.
]]

local Geom = require("ui/geometry")
local _ = require("gettext")

local A2 = require("pbui/device/a2")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Slider = require("pbui/widgets/slider")
local Theme = require("pbui/base/theme")
local Throttle = require("pbui/base/throttle")

local dp = Theme.dp

-- The shortest time between redraws while the slider is dragged (seconds)

local PageTab = Overlay.withTargets {}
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

function PageTab:layout(body)
    self.body = body
    local w = body.w

    -- The chosen button's frame, half its width each side of the icon (an even number)
    local border = dp(3)
    border = border + border % 2
    self.border = border
    local icon = Icons.size("bp_line_large")
    local button_w, button_h = icon.w + border, icon.h + border

    -- Hyphenations, against the right edge
    local switch = Icons.size("switch_on")
    local face = Theme.face("body")
    self.hyph_text = _("Hyphenations")
    local text_w = math.min(dp(180), Draw.textWidth(self.hyph_text, face))
    local gap = math.floor(dp(17) / 2)
    local buttons_y = body.y + dp(53)
    local center_y = buttons_y + math.floor(button_h / 2)
    self.switch_rect = Geom:new {
        x = w - dp(20) - switch.w,
        y = center_y - math.floor(switch.h / 2),
        w = switch.w,
        h = switch.h,
    }
    self.hyph_text_rect =
        Geom:new { x = self.switch_rect.x - gap - text_w, y = buttons_y, w = text_w, h = button_h }
    self.hyph_rect = Geom:new {
        x = self.hyph_text_rect.x,
        y = buttons_y,
        w = self.switch_rect.x + self.switch_rect.w - self.hyph_text_rect.x,
        h = button_h,
    }

    -- The buttons share what's left, up to dp(10) between them
    local left = dp(15)
    local group_gap = dp(24)
    local spare = self.hyph_rect.x - 6 * button_w - left - group_gap
    local spacing = math.max(0, math.min(dp(10), math.floor(spare / 4 + 0.5)))
    if spare < 0 then
        left = math.floor(left / 2)
        group_gap = math.floor(group_gap / 2)
    end
    self.buttons = {}
    local x = left
    for i, name in ipairs(SPACINGS) do
        table.insert(self.buttons, {
            kind = "spacing",
            value = name,
            icon = "bp_line_" .. name,
            rect = Geom:new { x = x, y = buttons_y, w = button_w, h = button_h },
        })
        x = x + button_w + (i < 3 and spacing or 0)
    end
    x = x + group_gap
    for i, name in ipairs(MARGINS) do
        table.insert(self.buttons, {
            kind = "margins",
            value = name,
            icon = "bp_padding_" .. name,
            rect = Geom:new { x = x, y = buttons_y, w = button_w, h = button_h },
        })
        x = x + button_w + (i < 3 and spacing or 0)
    end

    -- The font size along the bottom: −, the slider, + and the size
    local step = Icons.size("minus")
    local row_y = body.y + body.h - dp(16) - step.h
    self.size_row = Geom:new { x = 0, y = row_y, w = w, h = step.h }
    self.minus_rect = Geom:new { x = dp(10), y = row_y, w = step.w, h = step.h }
    self.points_rect =
        Geom:new { x = w - dp(10) - dp(10) - dp(100), y = row_y, w = dp(100), h = step.h }
    self.plus_rect = Geom:new { x = self.points_rect.x - step.w, y = row_y, w = step.w, h = step.h }
    self.slider =
        Slider:new { pointer = "fw2_slider_icon", dot = dp(4), thin = 1, rect = Geom:new {} }
    local pointer_h = self.slider.pointer_size.h
    local slider_x = self.minus_rect.x + self.minus_rect.w + dp(5)
    self.slider.rect = Geom:new {
        x = slider_x,
        y = row_y + math.floor((step.h - pointer_h) / 2),
        w = self.plus_rect.x - dp(5) - slider_x,
        h = pointer_h,
    }
    -- The slider's row is easier to hit than its pointer (Geom:intersectWith leaves a point's
    -- own pixel at the left and top edges out, so the rect starts a pixel before the first
    -- pixel it takes)
    self.slider_hit = Geom:new {
        x = self.slider.rect.x - 1,
        y = row_y - 1,
        w = self.slider.rect.w + 1,
        h = step.h + 1,
    }
    self:layoutTargets()
end

-- What a tap takes, in the order they're tried: the spacing and margin buttons (not the one
-- chosen), Hyphenations, − and +, then the slider, which shows no press. A press shows as
-- self.look (the button, or the switch) until the change is made, which takes a while: then
-- it shows as self.pending, and nothing else is taken.
function PageTab:layoutTargets()
    self.targets = {}
    for _i, button in ipairs(self.buttons) do
        -- The spacing buttons' row runs from the left edge to the Hyphenations switch
        local row = Geom:new { x = 0, y = button.rect.y, w = self.hyph_rect.x, h = button.rect.h }
        table.insert(self.targets, {
            id = button,
            field = "look",
            rect = row,
            hit = button.rect,
            enabled = function()
                return not self.pending and not self:selected(button)
            end,
            action = function()
                local set = button.kind == "spacing" and Options.setLineSpacing
                    or Options.setMargins
                self:apply(button.kind, button.value, row, function()
                    set(self.ui, button.value)
                end)
            end,
        })
    end
    table.insert(self.targets, {
        id = true,
        field = "hyph_look",
        rect = self.hyph_rect,
        enabled = function()
            return not self.pending
        end,
        action = function()
            local on = not Options.hyphenation(self.ui)
            self:apply("hyphenation", on, self.hyph_rect, function()
                Options.setHyphenation(self.ui, on)
            end)
        end,
    })
    for _i, button in ipairs { { "minus", self.minus_rect, -1 }, { "plus", self.plus_rect, 1 } } do
        table.insert(self.targets, {
            id = button[1],
            rect = self.size_row,
            hit = button[2],
            action = function()
                local pt = Options.fontPoints(self.ui) + button[3]
                if pt >= Options.MIN_POINTS and pt <= Options.MAX_POINTS then
                    Options.setFontPoints(self.ui, pt)
                end
                self.sheet:redraw(self.size_row)
            end,
        })
    end
    table.insert(self.targets, {
        rect = self.slider_hit,
        plain = true,
        action = function(pos)
            self:setPoints(self:pointsAt(pos.x))
        end,
    })
end

-- Pending choices show before the book is laid out again with them
function PageTab:chosen(button)
    local look = self.look
    if look and look.kind == button.kind then return look == button end
    local pending = self.pending and self.pending[button.kind]
    if pending then return pending == button.value end
    return self:selected(button)
end

-- What the book has now
function PageTab:selected(button)
    if button.kind == "spacing" then return Options.lineSpacing(self.ui) == button.value end
    return Options.margins(self.ui) == button.value
end

function PageTab:hyphenation()
    local pending = self.pending and self.pending.hyphenation
    if pending ~= nil then return pending end
    local on = Options.hyphenation(self.ui)
    if self.hyph_look then return not on end
    return on
end

-- The pressed look gives way to the pending one, held while the change is made, which takes
-- a while
function PageTab:apply(kind, value, rect, action)
    self.pending = { [kind] = value }
    action()
    self.pending = nil
    self.sheet:redraw(rect)
end

function PageTab:points()
    return self.drag_points or Options.fontPoints(self.ui)
end

function PageTab:paintSize(bb)
    local size_row = self.size_row
    Draw.fill(bb, size_row.x, size_row.y, size_row.w, size_row.h, Theme.WHITE)
    Draw.icon(bb, self.pressed == "minus" and "minus_inv" or "minus", self.minus_rect)
    Draw.icon(bb, self.pressed == "plus" and "plus_inv" or "plus", self.plus_rect)
    local pt = self:points()
    local fraction = (pt - Options.MIN_POINTS) / (Options.MAX_POINTS - Options.MIN_POINTS)
    self.slider:paintTo(bb, fraction, self.drag_x)
    Draw.text(bb, string.format("%d pt", pt), Theme.face("body"), self.points_rect)
end

function PageTab:paintTo(bb)
    local half = math.floor(self.border / 2)
    for _index, b in ipairs(self.buttons) do
        local r = b.rect
        Draw.icon(bb, b.icon, r)
        if self:chosen(b) then bb:paintBorder(r.x, r.y, r.w, r.h, half, Theme.BLACK) end
    end
    Draw.text(bb, self.hyph_text, Theme.face("body"), self.hyph_text_rect, "right")
    Draw.icon(bb, self:hyphenation() and "switch_on" or "switch_off", self.switch_rect)
    self:paintSize(bb)
end

function PageTab:inSlider(pos)
    return pos:intersectWith(self.slider_hit)
end

function PageTab:pointsAt(x)
    local f = self.slider:fractionAt(x)
    return math.floor(Options.MIN_POINTS + f * (Options.MAX_POINTS - Options.MIN_POINTS) + 0.5)
end

function PageTab:setPoints(points)
    points = math.max(Options.MIN_POINTS, math.min(Options.MAX_POINTS, points))
    if points == Options.fontPoints(self.ui) then
        self.sheet:redraw(self.size_row)
        return
    end
    self.drag_points = points
    self.sheet:press(nil, self.size_row, function()
        self.drag_points = nil
        Options.setFontPoints(self.ui, points)
        self.sheet:redraw(self.size_row)
    end)
end

function PageTab:onPan(ges)
    if not self.drag_x and not self:inSlider(ges.pos) then return end
    local x = self.slider:clampX(ges.pos.x)
    if x == self.drag_x then return end
    local first = self.drag_x == nil
    self.drag_x = x
    self.drag_points = self:pointsAt(x)
    -- Redrawn at most every Throttle.INTERVAL, at the latest position, in black and white
    if first then
        A2.begin()
        self.sheet:redraw(self.size_row, "ui")
    else
        self.drag_throttle = self.drag_throttle
            or Throttle.new(function()
                if self.drag_x then self.sheet:redraw(self.size_row, "a2") end
            end)
        self.drag_throttle:poke()
    end
end

function PageTab:cancel()
    if self.drag_throttle then self.drag_throttle:cancel() end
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
    if self.drag_x or self:inSlider(ges.pos) then self:endDrag((ges.end_pos or ges.pos).x) end
end

return PageTab
