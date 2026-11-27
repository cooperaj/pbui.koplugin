--[[--
Fast page blits: the book's page copied onto the screen with JIT-compiled loops over the
raw bytes, where KOReader's own copy goes pixel by pixel.

KOReader draws a page into a buffer of its own (CreDocument:drawCurrentView for EPUBs and
the like, Document:drawPage for PDFs and the rest), then copies it onto the screen with
blitFrom. Its C copy only takes whole rows at once between 8-bit grey buffers; anything
else goes a pixel at a time, through the screen's rotation, and in night mode (the
screen's buffer flagged inverted, the page's not) older KOReaders (v2026.07.2) fall back to
Lua for it. On a PocketBook Era Color (RGB24 screen, RGB32 pages) that's about a third of
a second for every page shown: about 300 ms in night mode, measured; the same per-pixel C
conversion in day mode.

Here, the page's copy goes through FastBlit.copy, which does, between unrotated buffers:
- the same type, both flagged alike: a memcpy a row;
- the same type, flagged differently (night mode): each byte inverted (alpha kept);
- RGB32 or 8-bit grey to RGB24 or RGB32, inverted or not, as KOReader's copy converts
  (RGB32's alpha dropped, grey to equal r, g, b, RGB24 to RGB32 opaque).
About 36 ms for an Era Color page, inverted and converted (LuaJIT on its ARM). Anything
else (rotated buffers, 4-bit and 16-bit types, a blit with a setter) is left to KOReader's
own blitFrom, unchanged.

The hook is a stand-in for the screen, given to those two drawing functions, whose blitFrom
is FastBlit.copy; everything else it's asked for is the screen's. KOReader's buffers'
methods live in tables local to ffi/blitbuffer.lua (ffi.metatype), so blitFrom itself
can't be replaced from outside: this catches the page, which is where the time goes.

A page's copy over FastBlit.SLOW_MS is logged, saying whether it went the fast way.

Self-contained (ffi, and KOReader's own modules only), to share: as a KOReader user patch,
copy this file to koreader/patches/2-fast-page-blit.lua; run that way (dofile, no module
name), it installs itself. From a plugin, require it and call FastBlit.install().
]]

local ffi = require("ffi")
local Blitbuffer = require("ffi/blitbuffer")
local logger = require("logger")
local time = require("ui/time")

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
                d[di] = 255 - s[si]; d[di + 1] = 255 - s[si + 1]; d[di + 2] = 255 - s[si + 2]
            end
        else
            for i = 0, n - 1 do
                local si, di = i * 4, i * 3
                d[di] = s[si]; d[di + 1] = s[si + 1]; d[di + 2] = s[si + 2]
            end
        end
    elseif st == RGB24 and dt == RGB32 then
        if inv then
            for i = 0, n - 1 do
                local si, di = i * 3, i * 4
                d[di] = 255 - s[si]; d[di + 1] = 255 - s[si + 1]; d[di + 2] = 255 - s[si + 2]; d[di + 3] = 255
            end
        else
            for i = 0, n - 1 do
                local si, di = i * 3, i * 4
                d[di] = s[si]; d[di + 1] = s[si + 1]; d[di + 2] = s[si + 2]; d[di + 3] = 255
            end
        end
    elseif st == BB8 and dt == RGB24 then
        if inv then
            for i = 0, n - 1 do
                local v, di = 255 - s[i], i * 3
                d[di] = v; d[di + 1] = v; d[di + 2] = v
            end
        else
            for i = 0, n - 1 do
                local v, di = s[i], i * 3
                d[di] = v; d[di + 1] = v; d[di + 2] = v
            end
        end
    elseif st == BB8 and dt == RGB32 then
        if inv then
            for i = 0, n - 1 do
                local v, di = 255 - s[i], i * 4
                d[di] = v; d[di + 1] = v; d[di + 2] = v; d[di + 3] = 255
            end
        else
            for i = 0, n - 1 do
                local v, di = s[i], i * 4
                d[di] = v; d[di + 1] = v; d[di + 2] = v; d[di + 3] = 255
            end
        end
    elseif st == dt and inv then
        if st == RGB32 or st == BB8A then
            -- Colours inverted, alpha kept (the alpha is RGB32's fourth byte, BB8A's second)
            local step = st == RGB32 and 4 or 2
            for i = 0, n - 1 do
                local b = i * step
                for c = 0, step - 2 do d[b + c] = 255 - s[b + c] end
                d[b + step - 1] = s[b + step - 1]
            end
        else
            for i = 0, n * BYTES[st] - 1 do d[i] = 255 - s[i] end
        end
    else
        return false
    end
    return true
end

-- What convertRow does (the same type uninverted is a memcpy)
local function handled(st, dt, inv)
    if st == dt then return st ~= RGB16 or not inv end
    return (st == RGB32 and dt == RGB24) or (st == RGB24 and dt == RGB32)
        or (st == BB8 and (dt == RGB24 or dt == RGB32))
end

--- dst:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h), fast, when it can be: returns
--- true if it was done, false to leave it to KOReader's blitFrom. Bounds as KOReader's.
function FastBlit.copy(dst, src, dest_x, dest_y, offs_x, offs_y, w, h)
    local st, dt = src:getType(), dst:getType()
    local inv = dst:getInverse() ~= src:getInverse()
    if not (BYTES[st] and BYTES[dt] and handled(st, dt, inv)) then return false end
    if dst:getRotation() ~= 0 or src:getRotation() ~= 0 then return false end
    w, h = w or src:getWidth(), h or src:getHeight()
    w, dest_x, offs_x = Blitbuffer.checkBounds(w, dest_x or 0, offs_x or 0, dst:getWidth(), src:getWidth())
    h, dest_y, offs_y = Blitbuffer.checkBounds(h, dest_y or 0, offs_y or 0, dst:getHeight(), src:getHeight())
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

-- A page's copy slower than this is logged (crash.log on a PocketBook), with how it went
FastBlit.SLOW_MS = 50

local function logSlow(start, fast, dst, src)
    local ms = time.to_ms(time.since(start))
    if ms > FastBlit.SLOW_MS then
        logger.info("fastblit: page copy took", ms, "ms,", fast and "fast" or "left to KOReader",
            "from type", src:getType(), "flag", src:getInverse(), "to type", dst:getType(),
            "flag", dst:getInverse(), "rotation", dst:getRotation())
    end
end

-- A stand-in for the target buffer: its blitFrom fast when it can be, everything else the
-- target's own
local function standIn(target)
    return setmetatable({
        blitFrom = function(_, src, dest_x, dest_y, offs_x, offs_y, w, h, setter, ...)
            local start = time.now()
            if setter == nil and FastBlit.copy(target, src, dest_x, dest_y, offs_x, offs_y, w, h) then
                return logSlow(start, true, target, src)
            end
            target:blitFrom(src, dest_x, dest_y, offs_x, offs_y, w, h, setter, ...)
            logSlow(start, false, target, src)
        end,
    }, {
        __index = function(_, k)
            local v = target[k]
            if type(v) ~= "function" then return v end
            return function(_, ...) return v(target, ...) end
        end,
    })
end

local function wrap(class, name)
    local own = class[name]
    if not own or class["fastblit_" .. name] then return end
    class["fastblit_" .. name] = own
    class[name] = function(doc, target, ...)
        if type(target) ~= "cdata" then return own(doc, target, ...) end
        return own(doc, standIn(target), ...)
    end
end

--- Hooks the page's drawing, once
function FastBlit.install()
    wrap(require("document/credocument"), "drawCurrentView")
    wrap(require("document/document"), "drawPage")
end

-- Run as a KOReader user patch (dofile: no module name): installed at once
if select("#", ...) == 0 then FastBlit.install() end

return FastBlit
