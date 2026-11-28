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
local ffi = require("ffi")
local TextWidget = require("ui/widget/textwidget")

local FastBlit = require("pbui/fastblit")
local Icons = require("pbui/icons")
local Theme = require("pbui/theme")

local Draw = {}

--- Draws a theme icon centred in rect. Returns false if there's no such icon.
function Draw.icon(bb, name, rect)
    local icon = Icons.widget(name)
    if not icon then return false end
    local size = icon:getSize()
    icon:paintTo(bb, rect.x + math.floor((rect.w - size.w) / 2), rect.y + math.floor((rect.h - size.h) / 2))
    return true
end

-- Night mode, and KOReader's C blitter -------------------------------------------------
--
-- KOReader shows night mode by flagging the screen's buffer inverted. Where its C blitter is
-- on, it only takes buffers with that flag off, or whose flags match; on 24-bit PocketBooks
-- (the Era Color) KOReader turns the C blitter off altogether (canUseCBB = no). Operations
-- on a flagged buffer go to Lua's slowest path, pixel by pixel, each pixel's place worked out
-- through the screen's rotation. A popup's full-screen fade that way froze the Era Color for
-- minutes (the watchdog's trace: lightenRect -> paintRect -> setter ->
-- getPhysicalCoordinates). So the plugin's own buffers keep the flag off, and what touches
-- the screen in bulk goes through these, which clear the screen's flag for a moment and do
-- the same thing to its raw pixels by KOReader's unflagged paths (C where it has them).

--- A buffer to draw in off the screen: the type of `like` (the screen's), the flag off, so
--- everything drawn in it goes through the C blitter. Blit it with Draw.blitFrom.
function Draw.buffer(w, h, like)
    return Blitbuffer.new(w, h, like:getType())
end

-- A buffer of the screen's type for Draw.blitFrom's copies from another type, kept for
-- the next one
local scratch

--- dst:blitFrom(src, ...) for buffers whose inverted flags may differ (one of them the
--- screen in night mode): what shows is the same as KOReader's own. Copying
--- between a flagged buffer and an unflagged one is an inverting copy of the raw pixels.
--- KOReader's C inverting copy only takes two buffers of one type (others end the
--- process), so from another type (the book's page, RGB32 or 8-bit grey, to the Era
--- Color's RGB24 screen) the pixels are first copied into a buffer of dst's type. Only
--- reached for what FastBlit.copy doesn't take (rotated buffers, other types) and KOReader
--- would otherwise copy per pixel.
function Draw.blitFrom(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    -- Fast where KOReader's own would be per pixel (fastblit.lua), the same bytes as below
    if FastBlit.copy(dst, src, dest_x, dest_y, offs_x, offs_y, w, h) then return end
    local di, si = dst:getInverse(), src:getInverse()
    -- KOReader's own when the flags match, or when it has better than per pixel for the pair
    if di == si or not FastBlit.generic(dst, src) then
        return dst:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h)
    end
    src:setInverse(0)
    if src:getType() ~= dst:getType() then
        offs_x, offs_y = offs_x or 0, offs_y or 0
        w = math.min(w or src:getWidth(), src:getWidth() - offs_x)
        h = math.min(h or src:getHeight(), src:getHeight() - offs_y)
        if w <= 0 or h <= 0 then src:setInverse(si) return end
        if not (scratch and scratch:getType() == dst:getType()
                and scratch:getWidth() == w and scratch:getHeight() == h) then
            if scratch then scratch:free() end
            scratch = Blitbuffer.new(w, h, dst:getType())
        end
        scratch:blitFrom(src, 0, 0, offs_x, offs_y, w, h)
        src:setInverse(si)
        src, offs_x, offs_y = scratch, 0, 0
    end
    dst:setInverse(0)
    dst:invertblitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h)
    dst:setInverse(di)
    if src ~= scratch then src:setInverse(si) end
end

--- bb:lightenRect on a flagged buffer, by KOReader's unflagged path: lightening what shows is darkening the raw
--- pixels by the same amount (255 - (255 - r)(1 - by) shown is r(1 - by) stored).
function Draw.lighten(bb, x, y, w, h, by)
    if bb:getInverse() == 0 then return bb:lightenRect(x, y, w, h, by) end
    bb:setInverse(0)
    bb:darkenRect(x, y, w, h, by)
    bb:setInverse(1)
end

--- bb:paintRect with a grey on a flagged buffer, by KOReader's unflagged path: the raw pixels get the colour inverted.
function Draw.fill(bb, x, y, w, h, color)
    color = color or Blitbuffer.COLOR_BLACK
    if bb:getInverse() == 0 then return bb:paintRect(x, y, w, h, color) end
    bb:setInverse(0)
    bb:paintRect(x, y, w, h, color:invert())
    bb:setInverse(1)
end

--- Draws a theme icon centred in rect, cut to it: for an icon bigger than its place. On the
--- device the theme's icons come with a background of their own, which would otherwise
--- cover what's around (a button's border).
-- A buffer for work on a region of the screen off it, kept and grown as needed: a view of
-- its corner is handed out, rather than a new buffer for every region
local region
local function regionBuffer(w, h, like)
    if not (region and region:getType() == like:getType()
            and region:getWidth() >= w and region:getHeight() >= h) then
        if region and region:getType() == like:getType() then
            w, h = math.max(w, region:getWidth()), math.max(h, region:getHeight())
        end
        if region then region:free() end
        region = Draw.buffer(w, h, like)
    end
    return region:viewport(0, 0, w, h)
end

--- Inverts a region of bb: in a buffer of its own, as pitfall (2) above says, and copied
--- back.
function Draw.invertRegion(bb, x, y, w, h)
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    if w <= 0 or h <= 0 then return end
    local tmp = regionBuffer(w, h, bb)
    Draw.blitFrom(tmp, bb, 0, 0, x, y, w, h)
    tmp:invertRect(0, 0, w, h)
    Draw.blitFrom(bb, tmp, x, y, 0, 0, w, h)
end

function Draw.iconClipped(bb, name, rect)
    local icon = Icons.widget(name)
    if not icon then return false end
    local x, y, w, h = bb:getBoundedRect(rect.x, rect.y, rect.w, rect.h)
    if w <= 0 or h <= 0 then return false end
    local size = icon:getSize()
    local tmp = regionBuffer(w, h, bb)
    Draw.blitFrom(tmp, bb, 0, 0, x, y, w, h)
    icon:paintTo(tmp, math.floor((rect.w - size.w) / 2) - (x - rect.x), math.floor((rect.h - size.h) / 2) - (y - rect.y))
    Draw.blitFrom(bb, tmp, x, y, 0, 0, w, h)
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

--- Draws a theme icon inverted inside a black circle filling rect, as the firmware's
--- image://resource_inv_circle/ provider gives a pressed header button. Inverted in a buffer
--- of its own (see "Two device pitfalls" (2)), and only the circle copied to bb.
function Draw.iconInvertedCircle(bb, name, rect)
    local w, h = rect.w, rect.h
    local tmp = Draw.buffer(w, h, bb)
    tmp:fill(Blitbuffer.COLOR_WHITE)
    local icon = Icons.widget(name)
    if icon then
        local size = icon:getSize()
        icon:paintTo(tmp, math.floor((w - size.w) / 2), math.floor((h - size.h) / 2))
    end
    tmp:invertRect(0, 0, w, h)
    local r = math.min(w, h) / 2
    local cy = h / 2
    for y = 0, h - 1 do
        local dy = y + 0.5 - cy
        if math.abs(dy) < r then
            local half = math.floor(math.sqrt(r * r - dy * dy) + 0.5)
            local x0 = math.floor(w / 2 - half)
            if half > 0 then Draw.blitFrom(bb, tmp, rect.x + x0, rect.y + y, x0, y, 2 * half, 1) end
        end
    end
    tmp:free()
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

-- Bytes a pixel, by buffer type (not 4-bit grey, two pixels a byte)
local BYTES = {
    [Blitbuffer.TYPE_BB8] = 1, [Blitbuffer.TYPE_BB8A] = 2, [Blitbuffer.TYPE_BBRGB16] = 2,
    [Blitbuffer.TYPE_BBRGB24] = 3, [Blitbuffer.TYPE_BBRGB32] = 4,
}

--- A copy of the raw pixels, whatever either buffer's inverted flag: what's stored in src
--- is what's stored in dst. Between buffers of one type, neither turned, a row at a time
--- (memcpy): KOReader's C copy only does that for 8-bit grey, and goes pixel by pixel
--- otherwise, about a quarter of a second for a page of the Era Color's RGB24 screen.
--- Anything else goes through KOReader's copy, with the flags off for it.
function Draw.copyRaw(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    local bytes = BYTES[dst:getType()]
    if bytes and dst:getType() == src:getType() and dst:getRotation() == 0 and src:getRotation() == 0
            and dest_x >= 0 and dest_y >= 0 and offs_x >= 0 and offs_y >= 0
            and dest_x + w <= dst:getWidth() and dest_y + h <= dst:getHeight()
            and offs_x + w <= src:getWidth() and offs_y + h <= src:getHeight() then
        local dp = ffi.cast("uint8_t *", dst.data)
        local sp = ffi.cast("uint8_t *", src.data)
        local ds, ss, n = dst.stride, src.stride, w * bytes
        for row = 0, h - 1 do
            ffi.copy(dp + (dest_y + row) * ds + dest_x * bytes, sp + (offs_y + row) * ss + offs_x * bytes, n)
        end
        return
    end
    local di, si = dst:getInverse(), src:getInverse()
    dst:setInverse(0)
    src:setInverse(0)
    dst:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h)
    dst:setInverse(di)
    src:setInverse(si)
end

--- A pixel, if it's on bb. Blitbuffer's setPixel doesn't check: on the device the screen's
--- buffer is InkView's shared memory, and a pixel past its end crashes KOReader. See
--- "Two device pitfalls" (1) above; use this for every single pixel drawn on the screen.
function Draw.pixel(bb, x, y, color)
    if x >= 0 and y >= 0 and x < bb:getWidth() and y < bb:getHeight() then
        bb:setPixel(x, y, color)
    end
end

--- The firmware dialogs' frame: a black rounded rect, and inside it, border in, a white
--- one. The radius is the outer corners'; by default the shared controls' (5.3 dp, plus
--- half the border).
function Draw.dialogFrame(bb, rect, border, radius)
    radius = radius or math.floor(Theme.dp(5.3) + border / 2)
    bb:paintRoundedRect(rect.x, rect.y, rect.w, rect.h, Theme.BLACK, radius)
    bb:paintRoundedRect(rect.x + border, rect.y + border, rect.w - 2 * border, rect.h - 2 * border,
        Theme.WHITE, math.max(0, radius - border))
end

--- A highlight colour's swatch, as the firmware's palettes draw it: a circle centred in
--- rect, and if ringed, a black ring around it.
function Draw.swatch(bb, rect, color, ringed)
    local dp = Theme.dp
    local cx, cy = rect.x + math.floor(rect.w / 2), rect.y + math.floor(rect.h / 2)
    if ringed then
        bb:paintCircle(cx, cy, dp(22.13), Theme.BLACK)
        bb:paintCircle(cx, cy, dp(22.13) - math.max(1, dp(1.6)), Theme.WHITE)
    end
    bb:paintCircle(cx, cy, dp(18.13), color)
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
