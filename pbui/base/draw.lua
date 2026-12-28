--[[--
Small drawing helpers shared by the plugin's screens. Single pixels go through Draw.pixel and
inverted icons are made once (Draw.iconInverted): both pitfalls only show on the device.
Detail: SilverBullet Projects/pbui/Drawing and refresh (Device-only drawing pitfalls)
]]

local Blitbuffer = require("ffi/blitbuffer")
local TextWidget = require("ui/widget/textwidget")
local ffi = require("ffi")
local xtext = require("libs/libkoreader-xtext")

local FastBlit = require("pbui/device/fastblit")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local Draw = {}

local function paintCentred(icon, bb, x, y, w, h)
    local size = icon:getSize()
    icon:paintTo(bb, x + math.floor((w - size.w) / 2), y + math.floor((h - size.h) / 2))
end

--- Draws a theme icon centred in rect, turned `turn` quarter turns clockwise if given (see
--- Icons.turnedWidget). Returns false if there's no such icon.
function Draw.icon(bb, name, rect, turn)
    local icon = (turn or 0) % 4 == 0 and Icons.widget(name) or Icons.turnedWidget(name, turn)
    if not icon then return false end
    paintCentred(icon, bb, rect.x, rect.y, rect.w, rect.h)
    return true
end

local ink_masks = {}

--- Draws a theme icon's ink alone, centred in rect: its strokes drawn, what's beneath
--- showing through the rest, as the firmware draws its icons over the page (the margin
--- note icons, noteicons.lua). The device's theme icons come with their transparent
--- pixels made white (Icons, fromIBitmap), which drawn as they are would hide what's
--- beneath; so the icon is drawn once on white in a buffer of its own, inverted there into
--- a mask (strokes 255), and black is painted through it as KOReader paints a glyph
--- (colorblitFrom). Returns false if there's no such icon.
function Draw.iconInk(bb, name, rect)
    local mask = ink_masks[name]
    if mask == nil then
        local icon = Icons.widget(name)
        mask = false
        if icon then
            local size = icon:getSize()
            mask = Blitbuffer.new(size.w, size.h, Blitbuffer.TYPE_BB8)
            mask:fill(Blitbuffer.COLOR_WHITE)
            icon:paintTo(mask, 0, 0)
            mask:invertRect(0, 0, size.w, size.h)
        end
        ink_masks[name] = mask
    end
    if not mask then return false end
    local w, h = mask:getWidth(), mask:getHeight()
    local x, y = rect.x + math.floor((rect.w - w) / 2), rect.y + math.floor((rect.h - h) / 2)
    -- Night mode: the raw pixels, black there being white (as Draw.fill)
    if bb:getInverse() == 0 then
        bb:colorblitFrom(mask, x, y, 0, 0, w, h, Blitbuffer.COLOR_BLACK)
    else
        bb:setInverse(0)
        bb:colorblitFrom(mask, x, y, 0, 0, w, h, Blitbuffer.COLOR_WHITE)
        bb:setInverse(1)
    end
    return true
end

-- KOReader shows night mode by flagging the screen's buffer inverted. Where its C blitter is
-- on, it only takes buffers with that flag off, or whose flags match; on 24-bit PocketBooks
-- KOReader turns the C blitter off altogether (canUseCBB = no). Operations on a flagged
-- buffer go to Lua's slowest path, pixel by pixel, each pixel's place worked out through
-- the screen's rotation. A popup's full-screen fade that way froze a 24-bit PocketBook for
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
--- screen in night mode): what shows is the same as KOReader's own. Copying between a flagged
--- buffer and an unflagged one is an inverting copy of the raw pixels. KOReader's C inverting
--- copy only takes two buffers of one type (others end the process), so from another type
--- (the book's page, RGB32 or 8-bit grey, to a 24-bit PocketBook's RGB24 screen) the pixels
--- are first copied into a buffer of dst's type. Only reached for what FastBlit.copy doesn't
--- take (rotated buffers, other types) and KOReader would otherwise copy per pixel.
function Draw.blitFrom(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    -- Fast where KOReader's own would be per pixel (fastblit.lua), the same bytes as below
    if FastBlit.copy(dst, src, dest_x, dest_y, offs_x, offs_y, w, h) then return end
    local dst_inverse, src_inverse = dst:getInverse(), src:getInverse()
    -- KOReader's own when the flags match, or when it has better than per pixel for the pair
    if dst_inverse == src_inverse or not FastBlit.generic(dst, src) then
        return dst:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h)
    end
    src:setInverse(0)
    if src:getType() ~= dst:getType() then
        offs_x, offs_y = offs_x or 0, offs_y or 0
        w = math.min(w or src:getWidth(), src:getWidth() - offs_x)
        h = math.min(h or src:getHeight(), src:getHeight() - offs_y)
        if w <= 0 or h <= 0 then
            src:setInverse(src_inverse)
            return
        end
        if
            not (
                scratch
                and scratch:getType() == dst:getType()
                and scratch:getWidth() == w
                and scratch:getHeight() == h
            )
        then
            if scratch then scratch:free() end
            scratch = Blitbuffer.new(w, h, dst:getType())
        end
        scratch:blitFrom(src, 0, 0, offs_x, offs_y, w, h)
        src:setInverse(src_inverse)
        src, offs_x, offs_y = scratch, 0, 0
    end
    dst:setInverse(0)
    dst:invertblitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h)
    dst:setInverse(dst_inverse)
    if src ~= scratch then src:setInverse(src_inverse) end
end

--- bb:lightenRect on a flagged buffer, by KOReader's unflagged path: lightening what shows is
--- darkening the raw pixels by the same amount (255 - (255 - r)(1 - by) shown is r(1 - by)
--- stored).
function Draw.lighten(bb, x, y, w, h, by)
    if bb:getInverse() == 0 then return bb:lightenRect(x, y, w, h, by) end
    bb:setInverse(0)
    bb:darkenRect(x, y, w, h, by)
    bb:setInverse(1)
end

--- bb:paintRect with a grey on a flagged buffer, by KOReader's unflagged path: the raw pixels
--- get the colour inverted.
function Draw.fill(bb, x, y, w, h, color)
    color = color or Blitbuffer.COLOR_BLACK
    if bb:getInverse() == 0 then return bb:paintRect(x, y, w, h, color) end
    bb:setInverse(0)
    bb:paintRect(x, y, w, h, color:invert())
    bb:setInverse(1)
end

-- A buffer for work on a region of the screen off it, kept and grown as needed: a view of
-- its corner is handed out, rather than a new buffer for every region
local region
local function regionBuffer(w, h, like)
    if
        not (
            region
            and region:getType() == like:getType()
            and region:getWidth() >= w
            and region:getHeight() >= h
        )
    then
        if region and region:getType() == like:getType() then
            w, h = math.max(w, region:getWidth()), math.max(h, region:getHeight())
        end
        if region then region:free() end
        region = Draw.buffer(w, h, like)
    end
    return region:viewport(0, 0, w, h)
end

--- Inverts the rect of a control that's pressed, on the screen itself. Only for a look the
--- caller redraws a moment later: bb:invertRect can leave the rect's last column partly
--- un-inverted on the device, which a redraw clears. What stays on the
--- screen is inverted by Draw.invertRegion or Draw.iconInverted instead.
function Draw.pressedInverted(bb, x, y, w, h)
    bb:invertRect(x, y, w, h)
end

--- Inverts a region of bb in a buffer of its own and copies it back: invertRect on the
--- screen leaves a stray column on the device.
function Draw.invertRegion(bb, x, y, w, h)
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    if w <= 0 or h <= 0 then return end
    local tmp = regionBuffer(w, h, bb)
    Draw.blitFrom(tmp, bb, 0, 0, x, y, w, h)
    tmp:invertRect(0, 0, w, h)
    Draw.blitFrom(bb, tmp, x, y, 0, 0, w, h)
end

--- Draws a theme icon centred in rect, cut to it: for an icon bigger than its place. On the
--- device the theme's icons come with a background of their own, which would otherwise
--- cover what's around (a button's border).
function Draw.iconClipped(bb, name, rect)
    local icon = Icons.widget(name)
    if not icon then return false end
    local x, y, w, h = bb:getBoundedRect(rect.x, rect.y, rect.w, rect.h)
    if w <= 0 or h <= 0 then return false end
    local tmp = regionBuffer(w, h, bb)
    Draw.blitFrom(tmp, bb, 0, 0, x, y, w, h)
    paintCentred(icon, tmp, rect.x - x, rect.y - y, rect.w, rect.h)
    Draw.blitFrom(bb, tmp, x, y, 0, 0, w, h)
    return true
end

--- Draws a theme icon centred in rect with its colours inverted, as the firmware's
--- image://resource_inv/ provider gives them (not the theme's "_inv" icons, which are the
--- pressed look). For icons on black, like the current row of a list.
--- Not drawn and then inverted on the screen: invertRect leaves a stray column on the device.
function Draw.iconInverted(bb, name, rect)
    local icon = Icons.invertedWidget(name)
    if not icon then return false end
    paintCentred(icon, bb, rect.x, rect.y, rect.w, rect.h)
    return true
end

--- Draws a theme icon inverted inside a black circle filling rect, as the firmware's
--- image://resource_inv_circle/ provider gives a pressed header button. Inverted in a buffer
--- of its own (invertRect on the screen leaves a stray column), and only the circle copied to bb.
function Draw.iconInvertedCircle(bb, name, rect)
    local w, h = rect.w, rect.h
    local tmp = Draw.buffer(w, h, bb)
    tmp:fill(Blitbuffer.COLOR_WHITE)
    local icon = Icons.widget(name)
    if icon then paintCentred(icon, tmp, 0, 0, w, h) end
    tmp:invertRect(0, 0, w, h)
    local radius = math.min(w, h) / 2
    local center_y = h / 2
    for y = 0, h - 1 do
        local dy = y + 0.5 - center_y
        if math.abs(dy) < radius then
            local half = math.floor(math.sqrt(radius * radius - dy * dy) + 0.5)
            local x0 = math.floor(w / 2 - half)
            if half > 0 then Draw.blitFrom(bb, tmp, rect.x + x0, rect.y + y, x0, y, 2 * half, 1) end
        end
    end
    tmp:free()
    return true
end

--- Draws a line of text in rect, centred vertically, and horizontally unless align is
--- "left", "right" or "start" (the side the text starts, in its own direction). Cut short
--- with an ellipsis if it's wider than rect. Returns its size.
function Draw.text(bb, text, face, rect, align, color)
    if align == "start" then align = Draw.isRTL(text, face) and "right" or "left" end
    local text_widget = TextWidget:new(Draw.ownDirection {
        text = text,
        face = face,
        max_width = rect.w,
        fgcolor = color,
    })
    local size = text_widget:getSize()
    local x = rect.x + math.floor((rect.w - size.w) / 2)
    if align == "left" then
        x = rect.x
    elseif align == "right" then
        x = rect.x + rect.w - size.w
    end
    text_widget:paintTo(bb, x, rect.y + math.floor((rect.h - size.h) / 2))
    text_widget:free()
    return size
end

--- A TextWidget's or TextBoxWidget's args, set to lay each paragraph out in its own direction
--- rather than the UI language's, as the stock reader does; text with no letters reads left
--- to right.
function Draw.ownDirection(args)
    args.auto_para_direction = true
    args.para_direction_rtl = false
    return args
end

--- Whether text reads right to left, by its first strong character; text with none reads left
--- to right.
function Draw.isRTL(text, face)
    local xt = xtext.new(text, face, true, false)
    xt:measure()
    return xt:getParaDirection(1) and true or false
end

function Draw.textWidth(text, face)
    local tw = TextWidget:new { text = text, face = face }
    local w = tw:getSize().w
    tw:free()
    return w
end

--- A copy of the raw pixels, whatever either buffer's inverted flag: what's stored in src
--- is what's stored in dst. Draw.blitFrom with both flags off, so where KOReader's own copy
--- would go pixel by pixel (between RGB buffers, say: about a quarter of a second a page)
--- it's done a row at a time.
function Draw.copyRaw(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    local dst_inverse, src_inverse = dst:getInverse(), src:getInverse()
    dst:setInverse(0)
    src:setInverse(0)
    Draw.blitFrom(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    dst:setInverse(dst_inverse)
    src:setInverse(src_inverse)
end

--- A pixel, if it's on bb. Blitbuffer's setPixel doesn't check: on the device the screen's
--- buffer is InkView's shared memory, and a pixel past its end crashes KOReader (SIGSEGV).
--- Use this for every single pixel drawn on the screen, never setPixel.
function Draw.pixel(bb, x, y, color)
    if x >= 0 and y >= 0 and x < bb:getWidth() and y < bb:getHeight() then
        bb:setPixel(x, y, color)
    end
end

-- KOReader's bb:paintCircle and bb:paintRoundedRect (its paintRoundedCorner) fill a pixel
-- at a time through setPixelClamped. LuaJIT can't compile their loops ("loop unroll limit
-- reached"), so each pixel is a call from uncompiled code into BB:getInverse, and in night
-- mode Color:invert. Enough of those (a screenful of colour swatches is about 100,000) and
-- LuaJIT blacklists those tiny helpers for good; at its next flush every per-pixel copy that
-- goes through them stops compiling, and a full-screen refresh on a colour PocketBook
-- takes 20 to 40 s until KOReader restarts (jitguard.lua undoes it, if it happens anyway).
-- So the plugin draws them here instead: KOReader's own midpoint loops, the same pixels,
-- but each run of them filled at once (paintRect for greys, FastBlit.fillRect for colours).
-- Whole-pixel coordinates and radii only, as the plugin's are.

-- A run of a shape's pixels in color, clipped: greys by KOReader's paintRect (as
-- Draw.fill), colours raw where FastBlit can, else by KOReader's paintRectRGB32
local function run(bb, x, y, w, h, color)
    if w <= 0 or h <= 0 then return end
    if ffi.istype(Blitbuffer.Color8, color) then return Draw.fill(bb, x, y, w, h, color) end
    if FastBlit.fillRect(bb, x, y, w, h, color) then return end
    bb:paintRectRGB32(x, y, w, h, color)
end

--- bb:paintCircle(cx, cy, r, color, w): a circle of radius r, w wide in from its edge
--- (filled if w is nil), the same pixels as KOReader's.
function Draw.circle(bb, center_x, center_y, radius, color, w)
    color = color or Blitbuffer.COLOR_BLACK
    if radius == 0 then return end
    if w == nil or w > radius then w = radius end
    local x, y, delta = 0, radius, 5 / 4 - radius
    local inner_radius = radius - w
    local x2, y2, delta2 = 0, inner_radius, 5 / 4 - inner_radius
    local thickness = radius - inner_radius
    run(bb, center_x, center_y + inner_radius + 1, 1, thickness, color)
    run(bb, center_x, center_y - radius, 1, thickness, color)
    run(bb, center_x + inner_radius + 1, center_y, thickness, 1, color)
    run(bb, center_x - radius, center_y, thickness, 1, color)
    while x < y do
        x = x + 1
        if delta > 0 then
            y = y - 1
            delta = delta + 2 * x - 2 * y + 2
        else
            delta = delta + 2 * x + 1
        end
        if x2 > y2 then
            y2 = y2 + 1
            x2 = x2 + 1
        else
            x2 = x2 + 1
            if delta2 > 0 then
                y2 = y2 - 1
                delta2 = delta2 + 2 * x2 - 2 * y2 + 2
            else
                delta2 = delta2 + 2 * x2 + 1
            end
        end
        -- KOReader's eight pixels for each of y down to y2 + 1, as eight runs
        thickness = y - y2
        if thickness > 0 then
            run(bb, center_x + x, center_y + y2 + 1, 1, thickness, color)
            run(bb, center_x + y2 + 1, center_y + x, thickness, 1, color)
            run(bb, center_x + y2 + 1, center_y - x, thickness, 1, color)
            run(bb, center_x + x, center_y - y, 1, thickness, color)
            run(bb, center_x - x, center_y - y, 1, thickness, color)
            run(bb, center_x - y, center_y - x, thickness, 1, color)
            run(bb, center_x - y, center_y + x, thickness, 1, color)
            run(bb, center_x - x, center_y + y2 + 1, 1, thickness, color)
        end
    end
    if radius == w then run(bb, center_x, center_y, 1, 1, color) end
end

-- KOReader's paintRoundedCorner, as runs
local function roundedCorners(bb, off_x, off_y, w, h, border_w, radius, color)
    if 2 * radius > h or 2 * radius > w or radius == 0 then return end
    radius = math.min(radius, h, w)
    if border_w > radius then border_w = radius end
    local x, y, delta = 0, radius, 5 / 4 - radius
    local inner_radius = radius - border_w
    local x2, y2, delta2 = 0, inner_radius, 5 / 4 - inner_radius
    local right, bottom = w - radius + off_x - 1, h - radius + off_y - 1
    local left, top = radius + off_x, radius + off_y
    while x < y do
        x = x + 1
        if delta > 0 then
            y = y - 1
            delta = delta + 2 * x - 2 * y + 2
        else
            delta = delta + 2 * x + 1
        end
        if x2 > y2 then
            y2 = y2 + 1
            x2 = x2 + 1
        else
            x2 = x2 + 1
            if delta2 > 0 then
                y2 = y2 - 1
                delta2 = delta2 + 2 * x2 - 2 * y2 + 2
            else
                delta2 = delta2 + 2 * x2 + 1
            end
        end
        local thickness = y - y2
        if thickness > 0 then
            run(bb, right + x, bottom + y2 + 1, 1, thickness, color)
            run(bb, right + y2 + 1, bottom + x, thickness, 1, color)
            run(bb, right + y2 + 1, top - x, thickness, 1, color)
            run(bb, right + x, top - y, 1, thickness, color)
            run(bb, left - x, top - y, 1, thickness, color)
            run(bb, left - y, top - x, thickness, 1, color)
            run(bb, left - y, bottom + x, thickness, 1, color)
            run(bb, left - x, bottom + y2 + 1, 1, thickness, color)
        end
    end
end

--- bb:paintRoundedRect(x, y, w, h, color, r): a filled rect with corners of radius r, the
--- same pixels as KOReader's (in a colour too, where KOReader's would be grey).
function Draw.roundedRect(bb, x, y, w, h, color, radius)
    color = color or Blitbuffer.COLOR_BLACK
    x, y, w, h = math.ceil(x), math.ceil(y), math.ceil(w), math.ceil(h)
    if not radius or radius == 0 then return run(bb, x, y, w, h, color) end
    if h < 2 * radius then radius = math.floor(h / 2) end
    if w < 2 * radius then radius = math.floor(w / 2) end
    roundedCorners(bb, x, y, w, h, radius, radius, color)
    -- KOReader's border r wide and its middle: a cross
    run(bb, x + radius, y, w - 2 * radius, h, color)
    run(bb, x, y + radius, radius, h - 2 * radius, color)
    run(bb, x + w - radius, y + radius, radius, h - 2 * radius, color)
end

--- A dialog frame's outer corner radius: radius if given, else the shared controls' (5.3 dp,
--- plus half the border)
function Draw.dialogRadius(border, radius)
    return radius or math.floor(Theme.dp(5.3) + border / 2)
end

--- The firmware dialogs' frame: a black rounded rect, and inside it, border in, a white
--- one. The radius is the outer corners' (Draw.dialogRadius).
function Draw.dialogFrame(bb, rect, border, radius)
    radius = Draw.dialogRadius(border, radius)
    Draw.roundedRect(bb, rect.x, rect.y, rect.w, rect.h, Theme.BLACK, radius)
    Draw.roundedRect(
        bb,
        rect.x + border,
        rect.y + border,
        rect.w - 2 * border,
        rect.h - 2 * border,
        Theme.WHITE,
        math.max(0, radius - border)
    )
end

--- A highlight colour's swatch, as the firmware's palettes draw it: a circle centred in
--- rect, and if ringed, a black ring around it.
function Draw.swatch(bb, rect, color, ringed)
    local dp = Theme.dp
    local center_x, center_y = rect.x + math.floor(rect.w / 2), rect.y + math.floor(rect.h / 2)
    if ringed then
        Draw.circle(bb, center_x, center_y, dp(22.13), Theme.BLACK)
        Draw.circle(bb, center_x, center_y, dp(22.13) - math.max(1, dp(1.6)), Theme.WHITE)
    end
    Draw.circle(bb, center_x, center_y, dp(18.13), color)
end

-- Rounded corners as the firmware draws them, by radius: for each row of a corner's square,
-- from its outer edge in, the column where the outline starts and where the inside starts.
-- A pixel is on the outline if its distance from the arc's centre is within half a pixel of
-- r, inside if nearer. Worked out once a radius, over a square r + 1 wide (PageButtons' own);
-- the boxes' corners use its first r rows and columns.
local corner_spans = {}
local function cornerSpans(radius)
    local rows = corner_spans[radius]
    if rows then return rows end
    rows = {}
    for dy = 0, radius do
        -- Nearer the centre as dx grows, so each test holds from some column on
        local outline, inside = radius + 1, radius + 1
        for dx = radius, 0, -1 do
            local dist = math.sqrt((radius - dx) ^ 2 + (radius - dy) ^ 2)
            if dist <= radius + 0.5 then outline = dx end
            if dist <= radius - 0.5 then inside = dx end
        end
        rows[dy] = { outline, inside }
    end
    corner_spans[radius] = rows
    return rows
end

-- Columns a to b (not b) of a corner's row, from its outer edge, in color
local function cornerSpan(bb, x, y, n, right, a, b, color)
    if color and b > a then Draw.fill(bb, right and x + n - b or x + a, y, b - a, 1, color) end
end

--- Paints a rounded corner of radius r: the n x n square (n is r, or r + 1) at x, y, the
--- arc's outside to its left (or right, if right) and top (or bottom, if bottom). The
--- outline in color, the inside in fill and the outside in outside, each only if given.
--- In spans through Draw.fill, so clipped and right in night mode.
function Draw.corner(bb, x, y, radius, size, right, bottom, color, fill, outside)
    local rows = cornerSpans(radius)
    for dy = 0, size - 1 do
        local row = rows[dy]
        local outline, inside = math.min(row[1], size), math.min(row[2], size)
        local py = bottom and y + size - 1 - dy or y + dy
        cornerSpan(bb, x, py, size, right, 0, outline, outside)
        cornerSpan(bb, x, py, size, right, outline, inside, color)
        cornerSpan(bb, x, py, size, right, inside, size, fill)
    end
end

--- A box with all four corners rounded with radius r, as the firmware's keyboard keys:
--- filled with fill, if given, then a 1 px outline in color.
function Draw.roundedBox(bb, x, y, w, h, radius, color, fill)
    if fill then
        Draw.fill(bb, x + radius, y, w - 2 * radius, h, fill)
        Draw.fill(bb, x, y + radius, radius, h - 2 * radius, fill)
        Draw.fill(bb, x + w - radius, y + radius, radius, h - 2 * radius, fill)
    end
    Draw.fill(bb, x + radius, y, w - 2 * radius, 1, color)
    Draw.fill(bb, x + radius, y + h - 1, w - 2 * radius, 1, color)
    Draw.fill(bb, x, y + radius, 1, h - 2 * radius, color)
    Draw.fill(bb, x + w - 1, y + radius, 1, h - 2 * radius, color)
    Draw.corner(bb, x, y, radius, radius, false, false, color, fill)
    Draw.corner(bb, x + w - radius, y, radius, radius, true, false, color, fill)
    Draw.corner(bb, x, y + h - radius, radius, radius, false, true, color, fill)
    Draw.corner(bb, x + w - radius, y + h - radius, radius, radius, true, true, color, fill)
end

--- A pressed key's look: a thick outline inside its edge, over the key as it is.
function Draw.pressedOutline(bb, rect, radius, color)
    for k = 0, Theme.dp(1.38) - 1 do
        Draw.roundedBox(
            bb,
            rect.x + k,
            rect.y + k,
            rect.w - 2 * k,
            rect.h - 2 * k,
            math.max(0, radius - k),
            color
        )
    end
end

--- A box open at the bottom, its top corners rounded with radius r, as the firmware's
--- buttons along the bottom of a list are drawn (they run off the screen): filled with
--- fill, if given, then a 1 px outline in color.
function Draw.topRoundedBox(bb, rect, radius, color, fill)
    local x, y, w, h = rect.x, rect.y, rect.w, rect.h
    if fill then
        -- Everything but the corners' squares, which are filled inside the curve below
        Draw.fill(bb, x + radius, y, w - 2 * radius, radius, fill)
        Draw.fill(bb, x, y + radius, w, h - radius, fill)
    end
    Draw.fill(bb, x + radius, y, w - 2 * radius, 1, color)
    Draw.fill(bb, x, y + radius, 1, h - radius, color)
    Draw.fill(bb, x + w - 1, y + radius, 1, h - radius, color)
    Draw.corner(bb, x, y, radius, radius, false, false, color, fill)
    Draw.corner(bb, x + w - radius, y, radius, radius, true, false, color, fill)
end

--- A dotted line, as the firmware's DottedSeparator draws: alternate pixels, one high.
--- Clipped to bb, as rows scrolled partly off the screen draw theirs below it: unclipped,
--- that crashed KOReader on the device. The dots stay where they'd be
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
