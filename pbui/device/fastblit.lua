--[[--
Fast page blits: the book's page copied onto the screen with JIT-compiled loops over the
raw bytes, but only where KOReader's own copy would go through its generic Lua blitter.

KOReader draws a page into a buffer of its own and copies it onto the screen with
blitFrom. On 24-bit PocketBooks (an RGB24 screen, RGB32 pages) KOReader turns
its C blitter off (canUseCBB = no), so that copy is Lua. Where KOReader has no dedicated
loop for the pair, it ends in BB:blitDefault, one per-pixel loop shared by every such copy
in the app. That loop is slow (about 45 ms a 1264 x 1680 page in day mode, 53 in night
mode), and worse, its compiled trace is specialised to the invert flag it first ran with:
after night mode flips the screen's flag, every page copy runs about five times slower
(about 250 ms) until LuaJIT next flushes its traces (koreader/koreader#16449).

- KOReader v2026.07.2 has no RGB32 to RGB24 loop: every page copy, day and night, goes
  through blitDefault.
- koreader-base #2585 (in nightlies since) adds one for unflagged copies: day mode is
  KOReader's own, but night mode (the screen flagged, the page not) still goes through
  blitDefault, and anything else that uses blitDefault in the other state (this plugin's
  own drawing, say) can still leave it slow.

So FastBlit doesn't decide by version. The first time it sees a kind of copy (types,
flags, rotation, C blitter on or off), it asks KOReader: it runs KOReader's own blitFrom
on two tiny buffers of that kind, with a call hook watching for blitDefault, and keeps the
answer. It copies only when KOReader would have used blitDefault; everything KOReader has
better code for (its C blitter, its dedicated Lua loops) is left to KOReader.

FastBlit.copy does, between unrotated buffers:
- the same type, both flagged alike: a memcpy a row;
- the same type, flagged differently (night mode): each byte inverted (alpha kept);
- RGB32 or 8-bit grey to RGB24 or RGB32, inverted or not, as KOReader's copy converts
  (RGB32's alpha dropped, grey to equal r, g, b, RGB24 to RGB32 opaque).
About 27 ms for a 1264 x 1680 page in day mode, 30 in night mode, with no slowdown after
night mode flips. Anything else (rotated buffers, 4-bit and 16-bit types, a blit with a
setter) is left to KOReader's own blitFrom, unchanged.

Two more of the same kind, where KOReader goes a pixel at a time with its C blitter off:
- a coloured highlight (ReaderView:drawHighlightRect: multiplyRectRGB in day mode,
  blendRectRGB32 in night mode), through the same stand-in: FastBlit.multiplyRect and
  FastBlit.blendRect, the same bytes as KOReader's, on unrotated RGB24 and RGB32 buffers;
- the screen put back after a colour PocketBook's dithered refresh (fb:restoreFromSavedBB,
  the whole screen whatever the refresh's size, 48 ms in day mode and 261 in night through
  blitDefault): FastBlit.restore puts the saved bytes back as they were.

The hook is a stand-in for the screen, given to ReaderView's page drawing functions, whose
blitFrom is FastBlit.copy; everything else it's asked for is the screen's. It's at
ReaderView, not the document, because crengine's call cache copies a page it already has
(a redraw after a menu closes, say) straight onto the target, past the document's
drawCurrentView. KOReader's buffers' methods live in tables local to ffi/blitbuffer.lua
(ffi.metatype), so blitFrom itself can't be replaced from outside.

Self-contained (ffi, and KOReader's own modules only), to share: as a KOReader user patch,
copy this file to koreader/patches/2-fast-page-blit.lua; run that way (dofile, no module
name), it installs itself. From a plugin, require it and call FastBlit.install().
]]

local Blitbuffer = require("ffi/blitbuffer")
local bit = require("bit")
local ffi = require("ffi")

local FastBlit = {}

local BB8, BB8A, RGB16 = Blitbuffer.TYPE_BB8, Blitbuffer.TYPE_BB8A, Blitbuffer.TYPE_BBRGB16
local RGB24, RGB32 = Blitbuffer.TYPE_BBRGB24, Blitbuffer.TYPE_BBRGB32

-- Bytes a pixel, for the types copied a row at a time
local BYTES = { [BB8] = 1, [BB8A] = 2, [RGB16] = 2, [RGB24] = 3, [RGB32] = 4 }

local u8p = ffi.typeof("uint8_t *")

-- One row, a pixel at a time, from type st to type dt (both 8-bit grey or RGB), inverted
-- or not. Each case is its own loop, so LuaJIT compiles each to straight code.
local function convertRow(d, s, n, st, dt, inv)
    if st == RGB32 and dt == RGB24 then
        if inv then
            for i = 0, n - 1 do
                local si, di = i * 4, i * 3
                d[di] = 255 - s[si]
                d[di + 1] = 255 - s[si + 1]
                d[di + 2] = 255 - s[si + 2]
            end
        else
            for i = 0, n - 1 do
                local si, di = i * 4, i * 3
                d[di] = s[si]
                d[di + 1] = s[si + 1]
                d[di + 2] = s[si + 2]
            end
        end
    elseif st == RGB24 and dt == RGB32 then
        if inv then
            for i = 0, n - 1 do
                local si, di = i * 3, i * 4
                d[di] = 255 - s[si]
                d[di + 1] = 255 - s[si + 1]
                d[di + 2] = 255 - s[si + 2]
                d[di + 3] = 255
            end
        else
            for i = 0, n - 1 do
                local si, di = i * 3, i * 4
                d[di] = s[si]
                d[di + 1] = s[si + 1]
                d[di + 2] = s[si + 2]
                d[di + 3] = 255
            end
        end
    elseif st == BB8 and dt == RGB24 then
        if inv then
            for i = 0, n - 1 do
                local v, di = 255 - s[i], i * 3
                d[di] = v
                d[di + 1] = v
                d[di + 2] = v
            end
        else
            for i = 0, n - 1 do
                local v, di = s[i], i * 3
                d[di] = v
                d[di + 1] = v
                d[di + 2] = v
            end
        end
    elseif st == BB8 and dt == RGB32 then
        if inv then
            for i = 0, n - 1 do
                local v, di = 255 - s[i], i * 4
                d[di] = v
                d[di + 1] = v
                d[di + 2] = v
                d[di + 3] = 255
            end
        else
            for i = 0, n - 1 do
                local v, di = s[i], i * 4
                d[di] = v
                d[di + 1] = v
                d[di + 2] = v
                d[di + 3] = 255
            end
        end
    elseif st == dt and inv then
        if st == RGB32 or st == BB8A then
            -- Colours inverted, alpha kept (the alpha is RGB32's fourth byte, BB8A's second)
            local step = st == RGB32 and 4 or 2
            for i = 0, n - 1 do
                local b = i * step
                for c = 0, step - 2 do
                    d[b + c] = 255 - s[b + c]
                end
                d[b + step - 1] = s[b + step - 1]
            end
        else
            for i = 0, n * BYTES[st] - 1 do
                d[i] = 255 - s[i]
            end
        end
    else
        return false
    end
    return true
end

-- What convertRow does (the same type uninverted is a memcpy)
local function handled(st, dt, inv)
    if st == dt then return st ~= RGB16 or not inv end
    return (st == RGB32 and dt == RGB24)
        or (st == RGB24 and dt == RGB32)
        or (st == BB8 and (dt == RGB24 or dt == RGB32))
end

-- Whether KOReader's blitFrom ends in blitDefault, per kind of copy, asked once
local generic_answers = {}

--- True if KOReader's own dst:blitFrom(src) (no setter) would go through its generic
--- per-pixel blitDefault for buffers like these: same types, invert flags and rotations,
--- with KOReader's C blitter as it is now. Asked of KOReader itself, once per kind.
function FastBlit.generic(dst, src)
    local st, dt = src:getType(), dst:getType()
    local si, di = src:getInverse(), dst:getInverse()
    local sr, dr = src:getRotation(), dst:getRotation()
    local cbb = Blitbuffer:getUseCBB() and 1 or 0
    local key = (((((st * 16 + dt) * 2 + si) * 2 + di) * 4 + sr) * 4 + dr) * 2 + cbb
    local answer = generic_answers[key]
    if answer == nil then
        local s, d = Blitbuffer.new(2, 2, st), Blitbuffer.new(2, 2, dt)
        s:setInverse(si)
        d:setInverse(di)
        s:setRotation(sr)
        d:setRotation(dr)
        local blitDefault = s.blitDefault
        local seen = false
        local hook, mask, count = debug.gethook()
        -- With a hook set LuaJIT runs uncompiled, so a compiled caller can't skip the hook
        debug.sethook(function()
            if debug.getinfo(2, "f").func == blitDefault then seen = true end
        end, "c")
        local ok = pcall(d.blitFrom, d, s, 0, 0, 0, 0, 2, 2)
        debug.sethook(hook, mask, count)
        s:free()
        d:free()
        answer = ok and seen
        generic_answers[key] = answer
    end
    return answer
end

--- dst:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h), fast, when KOReader's own
--- would be its generic per-pixel copy: returns true if it was done, false to leave it to
--- KOReader's blitFrom. Bounds as KOReader's.
function FastBlit.copy(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    local st, dt = src:getType(), dst:getType()
    local inv = dst:getInverse() ~= src:getInverse()
    if not (BYTES[st] and BYTES[dt] and handled(st, dt, inv)) then return false end
    if dst:getRotation() ~= 0 or src:getRotation() ~= 0 then return false end
    if not FastBlit.generic(dst, src) then return false end
    w, h = w or src:getWidth(), h or src:getHeight()
    w, dest_x, offs_x =
        Blitbuffer.checkBounds(w, dest_x or 0, offs_x or 0, dst:getWidth(), src:getWidth())
    h, dest_y, offs_y =
        Blitbuffer.checkBounds(h, dest_y or 0, offs_y or 0, dst:getHeight(), src:getHeight())
    if w <= 0 or h <= 0 then return true end
    local dp, sp = ffi.cast(u8p, dst.data), ffi.cast(u8p, src.data)
    local ds, ss = dst.stride, src.stride
    local db, sb = BYTES[dt], BYTES[st]
    for row = 0, h - 1 do
        local d = dp + (dest_y + row) * ds + dest_x * db
        local s = sp + (offs_y + row) * ss + offs_x * sb
        if st == dt and not inv then
            ffi.copy(d, s, w * db)
        else
            convertRow(d, s, w, st, dt, inv)
        end
    end
    return true
end

-- div255 as KOReader's (ffi/blitbuffer.lua)
local rshift = bit.rshift
local function div255(v)
    v = v + 128
    return rshift(rshift(v, 8) + v, 8)
end
FastBlit.div255 = div255 -- for highlightcolor.lua

-- An unrotated RGB24 or RGB32 buffer KOReader would fill a pixel at a time (its C
-- blitter off), its rect bounded as KOReader's: the first byte of the rect, bytes a pixel,
-- the stride and the bounded rect; nil if not
local function rgbRect(bb, x, y, w, h)
    local t = bb:getType()
    if (t ~= RGB24 and t ~= RGB32) or bb:getRotation() ~= 0 or bb:canUseCbb() then return end
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    if w <= 0 or h <= 0 then return false end
    local bytes = BYTES[t]
    return ffi.cast(u8p, bb.data) + y * bb.stride + x * bytes, bytes, bb.stride, w, h
end

--- bb:multiplyRectRGB(x, y, w, h, color), fast, where KOReader's own would go a pixel at
--- a time (setPixelMultiply): each pixel's r, g, b times color's, /255 as KOReader's, the
--- colour inverted first on a flagged buffer, RGB32's alpha kept. Returns true if done.
function FastBlit.multiplyRect(bb, x, y, w, h, color)
    local p, bytes, stride, rw, rh = rgbRect(bb, x, y, w, h)
    if p == nil then return false end
    if p == false then return true end
    local c = color and color:getColorRGB24() or Blitbuffer.ColorRGB24(0x80, 0x80, 0x80)
    local r, g, b = c.r, c.g, c.b
    if bb:getInverse() == 1 then
        r, g, b = 255 - r, 255 - g, 255 - b
    end
    for row = 0, rh - 1 do
        local d = p + row * stride
        for i = 0, (rw - 1) * bytes, bytes do
            d[i] = div255(d[i] * r)
            d[i + 1] = div255(d[i + 1] * g)
            d[i + 2] = div255(d[i + 2] * b)
        end
    end
    return true
end

--- bb:blendRectRGB32(x, y, w, h, color), fast, where KOReader's own would go a pixel at a
--- time (setPixelBlend): color over each pixel by its alpha, as KOReader's, the colour
--- inverted first on a flagged buffer (opaque: set, RGB32's alpha too; otherwise
--- RGB32's alpha kept). Returns true if done.
function FastBlit.blendRect(bb, x, y, w, h, color)
    local p, bytes, stride, rw, rh = rgbRect(bb, x, y, w, h)
    if p == nil then return false end
    if p == false then return true end
    local c = color and color:getColorRGB32() or Blitbuffer.ColorRGB32(0x80, 0x80, 0x80, 0xFF)
    local r, g, b, a = c.r, c.g, c.b, c.alpha
    if a == 0 then return true end
    if bb:getInverse() == 1 then
        r, g, b = 255 - r, 255 - g, 255 - b
    end
    local opaque, ainv = a == 0xFF, 255 - a
    local ra, ga, ba = r * a, g * a, b * a
    for row = 0, rh - 1 do
        local d = p + row * stride
        if opaque then
            for i = 0, (rw - 1) * bytes, bytes do
                d[i] = r
                d[i + 1] = g
                d[i + 2] = b
                if bytes == 4 then d[i + 3] = 0xFF end
            end
        else
            for i = 0, (rw - 1) * bytes, bytes do
                d[i] = div255(d[i] * ainv + ra)
                d[i + 1] = div255(d[i + 1] * ainv + ga)
                d[i + 2] = div255(d[i + 2] * ainv + ba)
            end
        end
    end
    return true
end

--- A rect of bb set to color, the same bytes as KOReader's setPixel a pixel would store
--- (the colour inverted on a flagged buffer, RGB32 taking its alpha), where KOReader's own
--- coloured fill would go a pixel at a time (paintRectRGB32 on RGB24). Returns true if done.
function FastBlit.fillRect(bb, x, y, w, h, color)
    local p, bytes, stride, rw, rh = rgbRect(bb, x, y, w, h)
    if p == nil then return false end
    if p == false then return true end
    local c = color:getColorRGB32()
    local r, g, b, a = c.r, c.g, c.b, c.alpha
    if bb:getInverse() == 1 then
        r, g, b = 255 - r, 255 - g, 255 - b
    end
    for row = 0, rh - 1 do
        local d = p + row * stride
        if bytes == 4 then
            for i = 0, (rw - 1) * 4, 4 do
                d[i] = r
                d[i + 1] = g
                d[i + 2] = b
                d[i + 3] = a
            end
        else
            for i = 0, (rw - 1) * 3, 3 do
                d[i] = r
                d[i + 1] = g
                d[i + 2] = b
            end
        end
    end
    return true
end

-- A stand-in for the target buffer: its blitFrom and coloured fills fast when they can be,
-- everything else the target's own
local function standIn(target)
    return setmetatable({
        blitFrom = function(_, src, dest_x, dest_y, offs_x, offs_y, w, h, setter, ...)
            if
                setter == nil and FastBlit.copy(target, src, dest_x, dest_y, offs_x, offs_y, w, h)
            then
                return
            end
            target:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h, setter, ...)
        end,
        multiplyRectRGB = function(_, x, y, w, h, color)
            if FastBlit.multiplyRect(target, x, y, w, h, color) then return end
            target:multiplyRectRGB(x, y, w, h, color)
        end,
        blendRectRGB32 = function(_, x, y, w, h, color)
            if FastBlit.blendRect(target, x, y, w, h, color) then return end
            target:blendRectRGB32(x, y, w, h, color)
        end,
    }, {
        __index = function(_, k)
            local v = target[k]
            if type(v) ~= "function" then return v end
            return function(_, ...)
                return v(target, ...)
            end
        end,
    })
end

-- ReaderView's functions that hand the screen's buffer to the document to draw the page,
-- and the one that draws a highlight on it (a coloured one by multiplyRectRGB in day mode,
-- blendRectRGB32 in night mode)
FastBlit.VIEW_DRAWS =
    { "drawPageView", "drawScrollView", "drawSinglePage", "drawScrollPages", "drawHighlightRect" }

local function wrap(class, name)
    local own = class[name]
    if not own or class["fastblit_" .. name] then return end
    class["fastblit_" .. name] = own
    class[name] = function(view, bb, ...)
        if type(bb) ~= "cdata" then return own(view, bb, ...) end
        return own(view, standIn(bb), ...)
    end
end

--- fb:restoreFromSavedBB(), fast: what a colour PocketBook's dithered refresh saved
--- (fb:saveCurrentBB, a bb:copy) goes back as the bytes it was, where KOReader's own would
--- put it back a pixel at a time (the whole screen, whatever the refresh's size). Returns
--- true if done.
function FastBlit.restore(fb)
    local bb, saved = fb.bb, fb.saved_bb
    if not (bb and saved) then return false end
    if
        saved:getType() ~= bb:getType()
        or saved.w ~= bb.w
        or saved.h ~= bb.h
        or saved.stride ~= bb.stride
        or saved:getRotation() ~= bb:getRotation()
        or saved:getInverse() ~= bb:getInverse()
    then
        return false
    end
    if not FastBlit.generic(bb, saved) then return false end
    ffi.copy(bb.data, saved.data, bb.stride * bb.h)
    saved:free()
    fb.saved_bb = nil
    return true
end

--- Hooks the page's drawing and the screen's restore after a dithered refresh, once
function FastBlit.install()
    local ReaderView = require("apps/reader/modules/readerview")
    for _, name in ipairs(FastBlit.VIEW_DRAWS) do
        wrap(ReaderView, name)
    end
    local Screen = require("device").screen
    local own = Screen and Screen.restoreFromSavedBB
    if own and not Screen.fastblit_restoreFromSavedBB then
        Screen.fastblit_restoreFromSavedBB = own
        Screen.restoreFromSavedBB = function(fb, ...)
            if FastBlit.restore(fb) then return end
            return own(fb, ...)
        end
    end
end

-- Run as a KOReader user patch (dofile: no module name): installed at once
if select("#", ...) == 0 then FastBlit.install() end

return FastBlit
