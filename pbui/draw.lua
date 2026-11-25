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

--- A dotted line, as the firmware's DottedSeparator draws: alternate pixels, one high.
function Draw.dottedLine(bb, x, y, w, color)
    for i = 0, w - 1, 2 do
        bb:setPixel(x + i, y, color)
    end
end

return Draw
