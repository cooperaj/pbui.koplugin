-- Fast page blits (fastblit.lua): FastBlit.copy gives the same bytes as KOReader's own
-- blitFrom for every pair of types it takes, flagged alike or not, at offsets; it takes a
-- copy only where KOReader's own would be its generic per-pixel blitDefault, and leaves
-- KOReader's C and dedicated Lua paths to KOReader; the page's drawing goes through it,
-- the call cache's redraws included; and the page drawn in day and night mode is the same
-- as KOReader's. Run with KOReader's C blitter off, as on 24-bit PocketBooks (canUseCBB = no).
-- (Not timed: on a PC LuaJIT makes KOReader's per-pixel copy fast too; it's the device's
-- ARM build that's slow.)
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local ReaderView = require("apps/reader/modules/readerview")
    local FastBlit = require("pbui/device/fastblit")
    local Screen = require("device").screen
    local ffi = require("ffi")

    local had_cbb = Blitbuffer:getUseCBB()
    Blitbuffer:setUseCBB(false)

    -- Every pair, against KOReader's copy
    local T = Blitbuffer
    local types = {
        BB8 = T.TYPE_BB8,
        BB8A = T.TYPE_BB8A,
        RGB16 = T.TYPE_BBRGB16,
        RGB24 = T.TYPE_BBRGB24,
        RGB32 = T.TYPE_BBRGB32,
    }
    local seed = 7
    local function rand()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed % 256
    end
    local function filled(t, w, h)
        local bb = Blitbuffer.new(w, h, t)
        local p = ffi.cast("uint8_t *", bb.data)
        for i = 0, tonumber(bb.stride) * h - 1 do
            p[i] = rand()
        end
        return bb
    end
    local function same(a, b)
        local pa, pb = ffi.cast("uint8_t *", a.data), ffi.cast("uint8_t *", b.data)
        for i = 0, tonumber(a.stride) * a:getHeight() - 1 do
            if pa[i] ~= pb[i] then return false, i end
        end
        return true
    end
    local done, left, bad, wrong_choice = 0, 0, {}, {}
    for sn, st in pairs(types) do
        for dn, dt in pairs(types) do
            for _, flags in ipairs { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
                local src = filled(st, 37, 23)
                local a = filled(dt, 41, 29)
                local b = a:copy()
                src:setInverse(flags[1])
                a:setInverse(flags[2])
                b:setInverse(flags[2])
                local generic = FastBlit.generic(a, src)
                if FastBlit.copy(a, src, 3, 5, 2, 1, 30, 40) then
                    done = done + 1
                    if not generic then
                        table.insert(
                            wrong_choice,
                            string.format("%s->%s %d%d", sn, dn, flags[1], flags[2])
                        )
                    end
                    b:blitFrom(src, 3, 5, 2, 1, 30, 40)
                    local ok, at = same(a, b)
                    if not ok then
                        table.insert(
                            bad,
                            string.format("%s->%s %d%d at %d", sn, dn, flags[1], flags[2], at)
                        )
                    end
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
    d.check(
        #wrong_choice == 0,
        "only taken where KOReader's is generic: " .. table.concat(wrong_choice, ", ")
    )
    d.check(done >= 10, "done fast: " .. done .. ", left to KOReader: " .. left)

    -- The page's own pair: night mode always KOReader's generic copy (taken), day mode taken
    -- only if this KOReader has no RGB32 to RGB24 loop of its own (koreader-base #2585)
    local page, screen = Blitbuffer.new(4, 4, T.TYPE_BBRGB32), Blitbuffer.new(4, 4, T.TYPE_BBRGB24)
    local has_loop = page.blitToRGB24 ~= page.blitDefault
    d.check(
        FastBlit.generic(screen, page) == not has_loop,
        "day page copy left to KOReader's own loop if it has one: " .. tostring(has_loop)
    )
    screen:setInverse(1)
    d.check(
        FastBlit.generic(screen, page) == true,
        "night page copy: KOReader's generic copy, taken"
    )
    page:free()
    screen:free()

    -- A highlight's colour (multiplyRectRGB, blendRectRGB32): the same bytes as KOReader's
    -- per-pixel fills, flagged or not, the rect partly off the buffer
    local fills_done, fill_bad = 0, {}
    local colors = {
        { "RGB32 opaque", Blitbuffer.ColorRGB32(0xFF, 0xD7, 0x00, 0xFF) },
        { "RGB32 alpha 0x33", Blitbuffer.ColorRGB32(0x2E, 0x8B, 0x57, 0x33) },
        { "RGB32 alpha 0", Blitbuffer.ColorRGB32(0x10, 0x20, 0x30, 0x00) },
        { "RGB24", Blitbuffer.ColorRGB24(0x80, 0x40, 0xC0) },
        { "grey", Blitbuffer.Color8(0x99) },
    }
    for dn, dt in pairs { RGB24 = T.TYPE_BBRGB24, RGB32 = T.TYPE_BBRGB32 } do
        for _, inverse in ipairs { 0, 1 } do
            for _, cc in ipairs(colors) do
                for _, op in ipairs {
                    { "multiply", "multiplyRect", "multiplyRectRGB" },
                    { "blend", "blendRect", "blendRectRGB32" },
                } do
                    local a = filled(dt, 41, 29)
                    local b = a:copy()
                    a:setInverse(inverse)
                    b:setInverse(inverse)
                    if FastBlit[op[2]](a, 30, 20, 20, 15, cc[2]) then
                        fills_done = fills_done + 1
                        b[op[3]](b, 30, 20, 20, 15, cc[2])
                        local ok, at = same(a, b)
                        if not ok then
                            table.insert(
                                fill_bad,
                                string.format("%s %s %s %d at %d", op[1], dn, cc[1], inverse, at)
                            )
                        end
                    end
                    a:free()
                    b:free()
                end
            end
        end
    end
    d.check(
        #fill_bad == 0,
        "highlight fills the same bytes as KOReader's: " .. table.concat(fill_bad, ", ")
    )
    d.check(fills_done == 40, "highlight fills done fast: " .. fills_done)

    -- The screen put back after a dithered refresh: the bytes saved, as KOReader's restore
    for _, inverse in ipairs { 0, 1 } do
        local fake = { bb = filled(T.TYPE_BBRGB24, 41, 29) }
        fake.bb:setInverse(inverse)
        local orig = fake.bb:copy()
        fake.saved_bb = fake.bb:copy()
        local p = ffi.cast("uint8_t *", fake.bb.data)
        for i = 0, tonumber(fake.bb.stride) * 29 - 1 do
            p[i] = 255 - p[i]
        end -- what the refresh changed
        local generic = FastBlit.generic(fake.bb, fake.saved_bb)
        local taken = FastBlit.restore(fake)
        d.check(
            taken == generic,
            "restore taken only where KOReader's is generic, "
                .. (inverse == 1 and "night" or "day")
                .. ": "
                .. tostring(generic)
        )
        if not taken then
            fake.bb:blitFullFrom(fake.saved_bb)
            fake.saved_bb:free()
            fake.saved_bb = nil
        end
        d.check(
            fake.saved_bb == nil and same(fake.bb, orig),
            "restore after a dithered refresh, the saved bytes back "
                .. (inverse == 1 and "night" or "day")
        )
        fake.bb:free()
        orig:free()
    end
    -- Its own copy, as taken on KOReader v2026.07.2 (whose restore is generic): the same
    -- bytes as KOReader's
    local own_generic = FastBlit.generic
    FastBlit.generic = function()
        return true
    end
    for _, inverse in ipairs { 0, 1 } do
        local fake = { bb = filled(T.TYPE_BBRGB24, 41, 29) }
        fake.bb:setInverse(inverse)
        local saved = fake.bb:copy()
        fake.saved_bb = saved:copy()
        local p = ffi.cast("uint8_t *", fake.bb.data)
        for i = 0, tonumber(fake.bb.stride) * 29 - 1 do
            p[i] = 255 - p[i]
        end
        local theirs = fake.bb:copy()
        theirs:setInverse(inverse)
        theirs:blitFullFrom(saved)
        d.check(
            FastBlit.restore(fake) and same(fake.bb, theirs),
            "restore's own copy the same bytes as KOReader's, "
                .. (inverse == 1 and "night" or "day")
        )
        fake.bb:free()
        saved:free()
        theirs:free()
    end
    FastBlit.generic = own_generic
    d.check(
        Screen.fastblit_restoreFromSavedBB ~= nil,
        "installed on the screen's restoreFromSavedBB"
    )

    -- With the C blitter on, its paths are KOReader's
    Blitbuffer:setUseCBB(true)
    local g1, g2 = Blitbuffer.new(4, 4, T.TYPE_BB8), Blitbuffer.new(4, 4, T.TYPE_BB8)
    d.check(
        FastBlit.generic(g2, g1) == false and not FastBlit.copy(g2, g1),
        "C blitter's copy left to KOReader"
    )
    g1:free()
    g2:free()
    Blitbuffer:setUseCBB(false)

    -- The page's drawing goes through it, redraws from the call cache too
    for _, name in ipairs(FastBlit.VIEW_DRAWS) do
        d.check(ReaderView["fastblit_" .. name] ~= nil, "installed on ReaderView:" .. name)
    end
    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local through = 0
    local own_copy = FastBlit.copy
    FastBlit.copy = function(...)
        through = through + 1
        return own_copy(...)
    end
    local view = ui.view
    local fn = view.view_mode == "page" and "drawPageView" or "drawScrollView"
    local w, h = Screen:getWidth(), Screen:getHeight()
    local function draw(f, inverse)
        local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB24)
        bb:fill(Blitbuffer.COLOR_WHITE)
        bb:setInverse(inverse)
        f(view, bb, 0, 0)
        return bb
    end
    for _, inverse in ipairs { 0, 1 } do
        ui.document:resetCallCache()
        through = 0
        local ours = draw(ReaderView[fn], inverse)
        d.check(through == 1, "the page through FastBlit.copy: " .. through)
        through = 0
        local again = draw(ReaderView[fn], inverse)
        d.check(through == 1, "the call cache's redraw through FastBlit.copy too: " .. through)
        local own = draw(ReaderView["fastblit_" .. fn], inverse)
        d.check(
            ui.document.buffer and ui.document.buffer:getType() ~= Blitbuffer.TYPE_BBRGB24,
            "the page's buffer another type than the screen's: "
                .. tostring(ui.document.buffer and ui.document.buffer:getType())
        )
        d.check(
            same(ours, own) and same(again, own),
            "the page the same as KOReader draws it, " .. (inverse == 1 and "night" or "day")
        )
        ours:free()
        again:free()
        own:free()
    end
    FastBlit.copy = own_copy

    -- A page turned in night mode: the page's white shows dark
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    ui:handleEvent(Event:new("GotoViewRel", 1))
    d.wait(1)
    local px = Screen.bb:getPixel(5, math.floor(Screen:getHeight() / 2)):getColor8().a
    d.check(
        Screen.bb:getInverse() == 1 and px == 255,
        "night mode: the margin's white stored white, shown dark"
    )
    d.shot("fastblit-night")
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    Blitbuffer:setUseCBB(had_cbb)
end
