--[[--
Small drawing helpers shared by the plugin's screens.
]]

local TextWidget = require("ui/widget/textwidget")

local Icons = require("pbui/icons")

local Draw = {}

--- Draws a theme icon centred in rect. Returns false if there's no such icon.
function Draw.icon(bb, name, rect)
    local icon = Icons.widget(name)
    if not icon then return false end
    local size = icon:getSize()
    icon:paintTo(bb, rect.x + math.floor((rect.w - size.w) / 2), rect.y + math.floor((rect.h - size.h) / 2))
    return true
end

--- Draws a line of text in rect, centred vertically, and horizontally unless align is
--- "left" or "right". Cut short with an ellipsis if it's wider than rect. Returns its size.
function Draw.text(bb, text, face, rect, align, color)
    local tw = TextWidget:new{ text = text, face = face, max_width = rect.w, fgcolor = color }
    local size = tw:getSize()
    local x = rect.x + math.floor((rect.w - size.w) / 2)
    if align == "left" then x = rect.x elseif align == "right" then x = rect.x + rect.w - size.w end
    tw:paintTo(bb, x, rect.y + math.floor((rect.h - size.h) / 2))
    tw:free()
    return size
end

--- The width of a line of text.
function Draw.textWidth(text, face)
    local tw = TextWidget:new{ text = text, face = face }
    local w = tw:getSize().w
    tw:free()
    return w
end

--- A pixel, if it's on bb. Blitbuffer's setPixel doesn't check: on the device the screen's
--- buffer is InkView's shared memory, and a pixel past its end crashes KOReader.
function Draw.pixel(bb, x, y, color)
    if x >= 0 and y >= 0 and x < bb:getWidth() and y < bb:getHeight() then
        bb:setPixel(x, y, color)
    end
end

--- A dotted line, as the firmware's DottedSeparator draws: alternate pixels, one high.
--- Clipped to bb, as rows scrolled partly off the screen draw theirs below it.
function Draw.dottedLine(bb, x, y, w, color)
    if y < 0 or y >= bb:getHeight() then return end
    local x0 = math.max(x, 0)
    x0 = x0 + (x0 - x) % 2 -- keep the dots where they'd be unclipped
    local x1 = math.min(x + w, bb:getWidth())
    for px = x0, x1 - 1, 2 do
        bb:setPixel(px, y, color)
    end
end

return Draw
