-- Fast page blits (fastblit.lua): FastBlit.copy gives the same bytes as KOReader's own
-- blitFrom for every pair of types it takes, flagged alike or not, at offsets, and leaves
-- the rest to KOReader; the page's drawing goes through it; and the page drawn in day and
-- night mode is the same as KOReader's. (Not timed: on a PC LuaJIT makes KOReader's
-- per-pixel copy fast too; it's the device's ARM build that's slow.)
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local CreDocument = require("document/credocument")
    local FastBlit = require("pbui/fastblit")
    local Screen = require("device").screen

    -- Every pair, against KOReader's copy
    local T = Blitbuffer
    local types = { BB8 = T.TYPE_BB8, BB8A = T.TYPE_BB8A, RGB16 = T.TYPE_BBRGB16, RGB24 = T.TYPE_BBRGB24, RGB32 = T.TYPE_BBRGB32 }
    local seed = 7
    local function rand()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed % 256
    end
    local function filled(t, w, h)
        local bb = Blitbuffer.new(w, h, t)
        local p = require("ffi").cast("uint8_t *", bb.data)
        for i = 0, tonumber(bb.stride) * h - 1 do p[i] = rand() end
        return bb
    end
    local function same(a, b)
        local pa, pb = require("ffi").cast("uint8_t *", a.data), require("ffi").cast("uint8_t *", b.data)
        for i = 0, tonumber(a.stride) * a:getHeight() - 1 do
            if pa[i] ~= pb[i] then return false, i end
        end
        return true
    end
    local done, left, bad = 0, 0, {}
    for sn, st in pairs(types) do
        for dn, dt in pairs(types) do
            for _, flags in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
                local src = filled(st, 37, 23)
                local a = filled(dt, 41, 29)
                local b = a:copy()
                src:setInverse(flags[1])
                a:setInverse(flags[2])
                b:setInverse(flags[2])
                if FastBlit.copy(a, src, 3, 5, 2, 1, 30, 40) then
                    done = done + 1
                    b:blitFrom(src, 3, 5, 2, 1, 30, 40)
                    local ok, at = same(a, b)
                    if not ok then table.insert(bad, string.format("%s->%s %d%d at %d", sn, dn, flags[1], flags[2], at)) end
                else
                    left = left + 1
                end
                src:free()
                a:free()
                b:free()
            end
        end
    end
    d.check(#bad == 0, "the same bytes as KOReader's copy: " .. table.concat(bad, ", "))
    d.check(done >= 30, "done fast: " .. done .. ", left to KOReader: " .. left)

    -- The page's drawing goes through it
    d.check(CreDocument.fastblit_drawCurrentView ~= nil, "installed")
    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local through = 0
    local own_copy = FastBlit.copy
    FastBlit.copy = function(...)
        through = through + 1
        return own_copy(...)
    end
    local doc, rect = ui.document, ui.view.visible_area
    local w, h = rect.w, rect.h
    local function draw(f, inverse)
        local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB24)
        bb:fill(Blitbuffer.COLOR_WHITE)
        bb:setInverse(inverse)
        f(doc, bb, 0, 0, rect)
        return bb
    end
    for _, inverse in ipairs({ 0, 1 }) do
        through = 0
        local ours = draw(CreDocument.drawCurrentView, inverse)
        d.check(through == 1, "the page through FastBlit.copy: " .. through)
        local own = draw(CreDocument.fastblit_drawCurrentView, inverse)
        d.check(doc.buffer and doc.buffer:getType() ~= Blitbuffer.TYPE_BBRGB24,
            "the page's buffer another type than the screen's: " .. tostring(doc.buffer and doc.buffer:getType()))
        d.check(same(ours, own), "the page the same as KOReader draws it, " .. (inverse == 1 and "night" or "day"))
        ours:free()
        own:free()
    end
    FastBlit.copy = own_copy

    -- A page turned in night mode: the page's white shows dark
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    ui:handleEvent(Event:new("GotoViewRel", 1))
    d.wait(1)
    local px = Screen.bb:getPixel(5, math.floor(Screen:getHeight() / 2)):getColor8().a
    d.check(Screen.bb:getInverse() == 1 and px == 255, "night mode: the margin's white stored white, shown dark")
    d.shot("fastblit-night")
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
end
