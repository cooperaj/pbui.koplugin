-- Circles and rounded rects (draw.lua): Draw.circle and Draw.roundedRect give the same
-- bytes as KOReader's bb:paintCircle and bb:paintRoundedRect, in day and night mode, for
-- greys and colours, clipped at the buffer's edges, rotated too; and they never go a pixel
-- at a time (setPixel), which is what got LuaJIT to blacklist KOReader's helpers on the
-- device. Run with KOReader's C blitter off, as on 24-bit PocketBooks (canUseCBB = no).
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local Draw = require("pbui/base/draw")
    local ffi = require("ffi")

    local had_cbb = Blitbuffer:getUseCBB()
    Blitbuffer:setUseCBB(false)

    local T = Blitbuffer
    local types = { BB8 = T.TYPE_BB8, RGB24 = T.TYPE_BBRGB24, RGB32 = T.TYPE_BBRGB32 }
    local greys = { black = T.COLOR_BLACK, white = T.COLOR_WHITE, grey = T.gray(0.5) }
    local colours =
        { red = T.ColorRGB32(0xE0, 0x40, 0x40, 0xFF), half = T.ColorRGB32(0x20, 0xA0, 0x60, 0x80) }

    local W, H = 61, 53
    local function pair(t, inverse, rotation)
        local a = Blitbuffer.new(W, H, t)
        local p = ffi.cast("uint8_t *", a.data)
        for i = 0, tonumber(a.stride) * H - 1 do
            p[i] = (i * 37) % 251
        end
        a:setInverse(inverse)
        a:setRotation(rotation)
        local b = a:copy()
        b:setInverse(inverse)
        b:setRotation(rotation)
        return a, b
    end
    local function same(a, b)
        local pa, pb = ffi.cast("uint8_t *", a.data), ffi.cast("uint8_t *", b.data)
        for i = 0, tonumber(a.stride) * H - 1 do
            if pa[i] ~= pb[i] then return false end
        end
        return true
    end

    -- Every case, against KOReader's own drawing
    local circles = {}
    for _index, r in ipairs { 1, 2, 3, 4, 5, 7, 9, 12, 18, 25 } do
        table.insert(circles, { 30, 26, r })
    end
    table.insert(circles, { 2, 3, 9 }) -- off the top left
    table.insert(circles, { W - 3, H - 2, 12 }) -- off the bottom right
    table.insert(circles, { 30, 26, 20, 4 }) -- a ring
    table.insert(circles, { 30, 26, 20, 0 })
    local rects = {
        { 5, 6, 40, 30, 7 },
        { 5, 6, 40, 30, 0 },
        { 5, 6, 40, 30 },
        { 5, 6, 40, 9, 8 },
        { 5, 6, 9, 30, 12 },
        { 3, 4, 20, 20, 10 },
        { 10, 10, 1, 1, 3 },
        { -6, -4, 30, 25, 9 },
        { W - 20, H - 15, 40, 30, 11 },
        { 0, 0, W, H, 25 },
    }
    local bad, cases = {}, 0
    for tn, t in pairs(types) do
        for _index, inverse in ipairs { 0, 1 } do
            for _index, rotation in ipairs { 0, 1 } do
                local function compare(what, ours, theirs)
                    local a, b = pair(t, inverse, rotation)
                    ours(a)
                    theirs(b)
                    cases = cases + 1
                    if not same(a, b) then
                        table.insert(
                            bad,
                            string.format("%s %s inv %d rot %d", what, tn, inverse, rotation)
                        )
                    end
                    a:free()
                    b:free()
                end
                local all = {}
                for n, c in pairs(greys) do
                    all[n] = c
                end
                for n, c in pairs(colours) do
                    all[n] = c
                end
                for cn, c in pairs(all) do
                    for _index, s in ipairs(circles) do
                        compare(
                            string.format(
                                "circle %s %d,%d r %d w %s",
                                cn,
                                s[1],
                                s[2],
                                s[3],
                                tostring(s[4])
                            ),
                            function(bb)
                                Draw.circle(bb, s[1], s[2], s[3], c, s[4])
                            end,
                            function(bb)
                                bb:paintCircle(s[1], s[2], s[3], c, s[4])
                            end
                        )
                    end
                end
                -- KOReader's rounded rect is grey only (paintRect)
                for cn, c in pairs(greys) do
                    for _index, s in ipairs(rects) do
                        compare(
                            string.format(
                                "rect %s %d,%d %dx%d r %s",
                                cn,
                                s[1],
                                s[2],
                                s[3],
                                s[4],
                                tostring(s[5])
                            ),
                            function(bb)
                                Draw.roundedRect(bb, s[1], s[2], s[3], s[4], c, s[5])
                            end,
                            function(bb)
                                bb:paintRoundedRect(s[1], s[2], s[3], s[4], c, s[5])
                            end
                        )
                    end
                end
            end
        end
    end
    d.check(
        #bad == 0,
        "the same bytes as KOReader's, "
            .. cases
            .. " cases: "
            .. table.concat(bad, "; ", 1, math.min(#bad, 8))
    )

    -- A colour rounded rect is in its colour (KOReader's would be grey)
    local bb = Blitbuffer.new(W, H, T.TYPE_BBRGB24)
    bb:fill(T.COLOR_WHITE)
    Draw.roundedRect(bb, 5, 5, 40, 30, colours.red, 8)
    local px = bb:getPixel(25, 20)
    d.check(px.r == 0xE0 and px.g == 0x40 and px.b == 0x40, "a colour rounded rect in its colour")

    -- Never a pixel at a time, on the device's screen type
    bb:setInverse(1)
    local set_pixel, per_pixel = bb.setPixel, 0
    local hook, mask, count = debug.gethook()
    debug.sethook(function()
        if debug.getinfo(2, "f").func == set_pixel then per_pixel = per_pixel + 1 end
    end, "c")
    Draw.circle(bb, 30, 26, 20, colours.red)
    Draw.circle(bb, 30, 26, 20, T.COLOR_BLACK)
    Draw.roundedRect(bb, 5, 5, 40, 30, T.COLOR_BLACK, 8)
    Draw.dialogFrame(bb, { x = 2, y = 2, w = 50, h = 40 }, 3)
    debug.sethook(hook, mask, count)
    d.check(per_pixel == 0, "no setPixel calls: " .. per_pixel)
    bb:free()

    Blitbuffer:setUseCBB(had_cbb)
end
