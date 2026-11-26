--[[--
Small drawing helpers shared by the plugin's screens.

Two device pitfalls
-------------------
Both of these only show on the PocketBook; the emulator draws the same code correctly, so
its tests can't catch them by looking at the result. Keep to the helpers here.

1. Single pixels must be clipped (Draw.pixel). Blitbuffer's setPixel doesn't check its
   coordinates. On the device the screen's buffer is InkView's shared memory, so a pixel
   past its end is a write outside it: KOReader dies with SIGSEGV (SEGV_ACCERR) and no Lua
   trace. In the emulator the same write lands in ordinary memory and goes unnoticed.
   It happened with long settings pages: a row scrolled partly off the bottom drew its
   dotted line below the screen. paintRect and the like clip; only per-pixel drawing
   needs Draw.pixel (dotted lines, rounded corners). Never call setPixel on the screen's
   buffer directly. tests/drive/settings-statusbar.lua checks the clipping.

2. Don't invert part of the screen to draw something that stays (Draw.iconInverted).
   On the device, bb:invertRect on the screen's buffer left the region's last column
   partly un-inverted, a faint dotted line (seen at the right of the contents' ＋/− on the
   current chapter's black row). The same call is right in the emulator, on RGB24 too, so
   it seems to be the device's ARM build. Inverted icons are made once in a small buffer
   of their own instead (Icons.invertedWidget). invertRect is still used for pressed
   looks, which are redrawn a moment later, so a stray column doesn't stay on screen.
]]

local Blitbuffer = require("ffi/blitbuffer")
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

--- Draws a theme icon centred in rect, cut to it: for an icon bigger than its place. On the
--- device the theme's icons come with a background of their own, which would otherwise
--- cover what's around (a button's border).
function Draw.iconClipped(bb, name, rect)
    local icon = Icons.widget(name)
    if not icon then return false end
    local x, y, w, h = bb:getBoundedRect(rect.x, rect.y, rect.w, rect.h)
    if w <= 0 or h <= 0 then return false end
    local size = icon:getSize()
    local tmp = Blitbuffer.new(w, h, bb:getType())
    tmp:blitFrom(bb, 0, 0, x, y, w, h)
    icon:paintTo(tmp, math.floor((rect.w - size.w) / 2) - (x - rect.x), math.floor((rect.h - size.h) / 2) - (y - rect.y))
    bb:blitFrom(tmp, x, y, 0, 0, w, h)
    tmp:free()
    return true
end

--- Draws a theme icon centred in rect with its colours inverted, as the firmware's
--- image://resource_inv/ provider gives them (not the theme's "_inv" icons, which are the
--- pressed look). For icons on black, like the current row of a list.
--- Not drawn and then inverted on the screen: see "Two device pitfalls" (2) above.
function Draw.iconInverted(bb, name, rect)
    local icon = Icons.invertedWidget(name)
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
--- buffer is InkView's shared memory, and a pixel past its end crashes KOReader. See
--- "Two device pitfalls" (1) above; use this for every single pixel drawn on the screen.
function Draw.pixel(bb, x, y, color)
    if x >= 0 and y >= 0 and x < bb:getWidth() and y < bb:getHeight() then
        bb:setPixel(x, y, color)
    end
end

--- A box open at the bottom, its top corners rounded with radius r, as the firmware's
--- buttons along the bottom of a list are drawn (they run off the screen): filled with
--- fill, if given, then a 1 px outline in color. Corners drawn pixel by pixel through
--- Draw.pixel, as the box runs off the bottom of the screen (pitfall 1 above).
function Draw.topRoundedBox(bb, rect, r, color, fill)
    local x, y, w, h = rect.x, rect.y, rect.w, rect.h
    if fill then
        -- Everything but the corners' squares, which are filled inside the curve below
        bb:paintRect(x + r, y, w - 2 * r, r, fill)
        bb:paintRect(x, y + r, w, h - r, fill)
    end
    bb:paintRect(x + r, y, w - 2 * r, 1, color)
    bb:paintRect(x, y + r, 1, h - r, color)
    bb:paintRect(x + w - 1, y + r, 1, h - r, color)
    for dy = 0, r - 1 do
        for dx = 0, r - 1 do
            local dist = math.sqrt((r - dx) ^ 2 + (r - dy) ^ 2)
            for _, px in ipairs({ x + dx, x + w - 1 - dx }) do
                if dist <= r + 0.5 and dist > r - 0.5 then
                    Draw.pixel(bb, px, y + dy, color)
                elseif dist <= r - 0.5 and fill then
                    Draw.pixel(bb, px, y + dy, fill)
                end
            end
        end
    end
end

--- A dotted line, as the firmware's DottedSeparator draws: alternate pixels, one high.
--- Clipped to bb, as rows scrolled partly off the screen draw theirs below it: unclipped,
--- that crashed KOReader on the device (pitfall 1 above). The dots stay where they'd be
--- if the line weren't clipped, so a partly hidden row's dots don't shift.
function Draw.dottedLine(bb, x, y, w, color)
    if y < 0 or y >= bb:getHeight() then return end
    local x0 = math.max(x, 0)
    x0 = x0 + (x0 - x) % 2 -- keep the dots where they'd be unclipped
    local x1 = math.min(x + w, bb:getWidth())
    for px = x0, x1 - 1, 2 do
        bb:setPixel(px, y, color)
    end
end

--- The same, down: alternate pixels, one wide, clipped to bb.
function Draw.dottedLineDown(bb, x, y, h, color)
    if x < 0 or x >= bb:getWidth() then return end
    local y0 = math.max(y, 0)
    y0 = y0 + (y0 - y) % 2
    local y1 = math.min(y + h, bb:getHeight())
    for py = y0, y1 - 1, 2 do
        bb:setPixel(x, py, color)
    end
end

return Draw
