--[[--
The firmware's slider: a thin track between two end dots, a thick line from the start to
the pointer, and the pointer, an image. The reader's page slider (its Scroller.qml) and the
shared controls' slider (com.pocketbook.controls' Scroller, used by the frontlight) are
drawn the same way at different sizes.

    local slider = Slider:new{ rect = ..., pointer = "fw2_slider_icon", dot = dp(4), thin = 1 }
    slider:paintTo(bb, fraction)       -- fraction of the way along, 0 to 1
    slider:fractionAt(x)               -- the fraction under a point

With steps (a number of steps between the ends), a tick across the track at each step
between them, as the shared controls' GradationScroller: pixelsFromDesign(21) high, the
track's thickness wide.
]]

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local fd = Theme.fromDesign

local Slider = {}
Slider.__index = Slider

--- rect: the slider's area; its height is the pointer's.
--- pointer, pointer_disabled: theme icons. dot: the end dots' diameter.
--- thin: the track's thickness; the thick line is 2 x thin + (thin % 2), as the firmware's.
function Slider:new(o)
    o = setmetatable(o, self)
    o.enabled = o.enabled ~= false
    o.thin = o.thin or 1
    o.pointer_size = Icons.size(o.pointer, Theme.dp(32))
    return o
end

-- The track runs between the pointer's centres at either end
function Slider:ends()
    local half = math.floor(self.pointer_size.w / 2)
    return self.rect.x + half, self.rect.x + self.rect.w - half
end

--- A finger's x, to the nearest pixel, held between the pointer's ends.
function Slider:clampX(x)
    local x0, x1 = self:ends()
    return math.max(x0, math.min(x1, math.floor(x + 0.5)))
end

function Slider:fractionAt(x)
    local x0, x1 = self:ends()
    return math.max(0, math.min(1, (x - x0) / (x1 - x0)))
end

function Slider:xAt(fraction)
    local x0, x1 = self:ends()
    return math.floor(x0 + fraction * (x1 - x0) + 0.5)
end

--- Draws the slider with its pointer at fraction, or at pointer_x if given. With
--- hide_pointer, only the track and the thick line, as while the firmware's is dragged.
function Slider:paintTo(bb, fraction, pointer_x, hide_pointer)
    local rect = self.rect
    local color = self.enabled and Theme.BLACK or Theme.GREY
    local center_y = rect.y + math.floor((rect.h - 1) / 2)
    local x0, x1 = self:ends()
    local radius = math.floor(self.dot / 2)
    local thin = self.thin
    local thick = 2 * thin + (thin % 2)
    Draw.circle(bb, x0 + radius, center_y, radius, color)
    Draw.circle(bb, x1 - radius, center_y, radius, color)
    local inset = Theme.dp(2)
    Draw.fill(bb, x0 + inset, center_y - math.floor(thin / 2), x1 - x0 - 2 * inset, thin, color)
    local knob_x = pointer_x or self:xAt(fraction)
    if knob_x > x0 + inset then
        Draw.fill(
            bb,
            x0 + inset,
            center_y - math.floor(thick / 2),
            knob_x - x0 - inset,
            thick,
            color
        )
    end
    if self.steps and self.steps > 1 then
        local tick_h = fd(21)
        for i = 1, self.steps - 1 do
            local tick_x = self:xAt(i / self.steps)
            Draw.fill(
                bb,
                tick_x - math.floor(thin / 2),
                center_y - math.floor(tick_h / 2),
                thin,
                tick_h,
                color
            )
        end
    end
    if not hide_pointer then
        local icon =
            Icons.widget(self.enabled and self.pointer or (self.pointer_disabled or self.pointer))
        if icon then icon:paintTo(bb, knob_x - math.floor(self.pointer_size.w / 2), rect.y) end
    end
end

return Slider
