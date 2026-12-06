-- Coloured highlights as the firmware's (highlightcolor.lua): in night mode (the screen
-- flagged inverted) a coloured highlight's stored bytes are what day mode stores (black text
-- on the full colour), the rest of the page left inverted; on every buffer type, rotated,
-- with KOReader's C blitter on and off; the firmware's palette; the HQ refresh of colour on a
-- colour PocketBook whose KOReader lacks koreader-base #2605.
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local ReaderView = require("apps/reader/modules/readerview")
    local HighlightColor = require("pbui/device/highlightcolor")
    local Patch = require("pbui/base/patch")
    local ffi = require("ffi")

    d.check(
        Patch.original(ReaderView, "drawHighlightRect") ~= nil,
        "installed on ReaderView:drawHighlightRect"
    )
    d.check(
        Blitbuffer.HIGHLIGHT_COLORS.green == "#00FF00"
            and Blitbuffer.HIGHLIGHT_COLORS.purple == "#FF00FF"
            and Blitbuffer.HIGHLIGHT_COLORS.yellow == "#FFFF00"
            and Blitbuffer.HIGHLIGHT_COLORS.blue == "#00FFFF",
        "the firmware's marker colours"
    )

    local ui = d.reader()
    local view = ui.view
    local had_cbb = Blitbuffer:getUseCBB()
    local own = Patch.original(ReaderView, "drawHighlightRect")

    local seed = 3
    local function rand()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed % 256
    end
    -- A page's stored bytes: random, alpha opaque
    local function page(t, w, h, rotation)
        local bb = Blitbuffer.new(w, h, t)
        local p = ffi.cast("uint8_t *", bb.data)
        for i = 0, tonumber(bb.stride) * h - 1 do
            p[i] = rand()
        end
        if t == Blitbuffer.TYPE_BBRGB32 then
            for i = 3, tonumber(bb.stride) * h - 1, 4 do
                p[i] = 0xFF
            end
        end
        bb:setRotation(rotation)
        return bb
    end
    local function bytes(bb)
        return ffi.string(bb.data, tonumber(bb.stride) * bb.h)
    end
    -- The same page as night mode stores it: every byte inverted (alpha kept), flagged
    local function night(day)
        local bb = day:copy()
        local p = ffi.cast("uint8_t *", bb.data)
        local t = bb:getType()
        for i = 0, tonumber(bb.stride) * bb.h - 1 do
            if not (t == Blitbuffer.TYPE_BBRGB32 and i % 4 == 3) then p[i] = 255 - p[i] end
        end
        bb:setInverse(1)
        return bb
    end

    local color = Blitbuffer.colorFromName("green")
    local rect = { x = 5, y = 4, w = 17, h = 9 }
    local bad = {}
    local T = Blitbuffer
    for _index, cbb in ipairs { false, true } do
        Blitbuffer:setUseCBB(cbb)
        for tn, t in pairs { RGB24 = T.TYPE_BBRGB24, RGB32 = T.TYPE_BBRGB32 } do
            for _index, rotation in ipairs { 0, 1 } do
                local day = page(t, 31, 23, rotation)
                local nb = night(day)
                local unlit = bytes(nb)
                -- Day: KOReader's own (multiply)
                own(view, day, 0, 0, rect, "lighten", color)
                -- Night: through the stand-in
                ReaderView.drawHighlightRect(view, nb, 0, 0, rect, "lighten", color)
                -- Inside the rect, day's bytes; outside, night's untouched
                local want = night(day)
                local pw = ffi.cast("uint8_t *", want.data)
                local pu = ffi.cast(ffi.typeof("const uint8_t *"), unlit)
                local px, py, pw_, ph = day:getPhysicalRect(rect.x, rect.y, rect.w, rect.h)
                local bpp = t == T.TYPE_BBRGB32 and 4 or 3
                for y = 0, day.h - 1 do
                    for x = 0, day.w - 1 do
                        local inside = x >= px and x < px + pw_ and y >= py and y < py + ph
                        for c = 0, bpp - 1 do
                            local i = y * tonumber(day.stride) + x * bpp + c
                            if inside then
                                pw[i] = ffi.cast("uint8_t *", day.data)[i]
                            else
                                pw[i] = pu[i]
                            end
                        end
                    end
                end
                if bytes(nb) ~= bytes(want) then
                    table.insert(
                        bad,
                        string.format("%s rot %d cbb %s", tn, rotation, tostring(cbb))
                    )
                end
                d.check(nb:getInverse() == 1, "the screen still flagged after: " .. tn)
                day:free()
                nb:free()
                want:free()
            end
        end
    end
    Blitbuffer:setUseCBB(had_cbb)
    d.check(
        #bad == 0,
        "night highlight = day's bytes inside, night's outside: " .. table.concat(bad, ", ")
    )

    -- Day mode is KOReader's own, untouched
    local a = page(T.TYPE_BBRGB24, 31, 23, 0)
    local b = a:copy()
    own(view, a, 0, 0, rect, "lighten", color)
    ReaderView.drawHighlightRect(view, b, 0, 0, rect, "lighten", color)
    d.check(bytes(a) == bytes(b), "day mode: KOReader's own multiply")
    a:free()
    b:free()

    -- HQ refresh: only on a colour PocketBook without #2605 (panel_has_color)
    local calls = {}
    local function fakeScreen(has_2605)
        local s = {
            bb = { w = 100, h = 100 },
            device = {
                hasColorScreen = function()
                    return true
                end,
            },
            refreshPartialImp = function()
                table.insert(calls, "partial")
            end,
            refreshUIImp = function()
                table.insert(calls, "ui")
            end,
            refreshFlashPartialImp = function()
                table.insert(calls, "hq")
            end,
            refreshFlashUIImp = function()
                table.insert(calls, "hq")
            end,
            refreshFastImp = function(_fb, _x, _y, _w, _h, dither)
                table.insert(calls, "fast " .. tostring(dither))
            end,
            panel_has_color = has_2605 and true or nil,
        }
        return s
    end
    local Device = require("device")
    local own_pb = Device.isPocketBook
    Device.isPocketBook = function()
        return true
    end
    d.check(
        HighlightColor.needsHQ(fakeScreen(false)) == true,
        "HQ shim on a colour PocketBook without #2605"
    )
    d.check(HighlightColor.needsHQ(fakeScreen(true)) == false, "no HQ shim once KOReader has #2605")
    local s = fakeScreen(false)
    HighlightColor.installRefresh(s)
    s:refreshPartialImp(0, 0, 10, 10, true) -- colour
    s:refreshUIImp(0, 0, 10, 10, nil) -- over the colour last shown
    s:refreshPartialImp(0, 0, 100, 100, nil) -- a page without colour, over colour: HQ, then clear
    s:refreshPartialImp(0, 0, 10, 10, nil) -- nothing coloured left
    s:refreshUIImp(0, 0, 10, 10, nil)
    s:refreshFastImp(0, 0, 10, 10, true) -- a fast one never dithered (#2613)
    s:refreshPartialImp(0, 0, 10, 10, true) -- colour again
    HighlightColor.plainRefresh { x = 0, y = 0, w = 100, h = 100 }
    s:refreshUIImp(5, 5, 10, 10, nil) -- not the popup's: over colour, HQ
    s:refreshUIImp(0, 0, 100, 100, nil) -- the popup opening: plain
    s:refreshPartialImp(0, 0, 10, 10, true)
    HighlightColor.plainRefresh { x = 0, y = 0, w = 100, h = 100 }
    s:refreshUIImp(0, 0, 100, 100, true) -- a popup with colour of its own: HQ
    s:refreshUIImp(0, 0, 10, 10, true)
    s:refreshUIImp(0, 0, 100, 100, nil) -- the plain request used up: over colour, HQ
    d.check(
        table.concat(calls, ",") == "hq,hq,hq,partial,ui,fast false,hq,hq,ui,hq,hq,hq,hq",
        "refreshes: " .. table.concat(calls, ",")
    )

    -- Just after a full refresh, the whole screen again (the device's show events on
    -- opening a book) stays plain, colour or not; a smaller refresh or any input ends that
    calls = {}
    local s2 = fakeScreen(false)
    s2.refreshFullImp = function()
        table.insert(calls, "full")
    end
    HighlightColor.installRefresh(s2)
    s2:refreshPartialImp(0, 0, 10, 10, true) -- colour shown
    s2:refreshFullImp(0, 0, 100, 100)
    s2:refreshUIImp(0, 0, 100, 100, true) -- the whole screen again, twice: plain
    s2:refreshUIImp(0, 0, 100, 100, true)
    s2:refreshUIImp(0, 0, 10, 10, true) -- a smaller one: HQ, and the full one's over
    s2:refreshUIImp(0, 0, 100, 100, true) -- HQ again
    s2:refreshFullImp(0, 0, 100, 100)
    -- Input ends it: an event through UIManager's hooked handler (a handler of the test's
    -- own, doing nothing)
    local UIManager = require("ui/uimanager")
    d.check(Patch.original(UIManager, "handleInputEvent") ~= nil, "the input hook in place")
    UIManager.event_handlers.pbui_test = function() end
    UIManager:handleInputEvent("pbui_test")
    UIManager.event_handlers.pbui_test = nil
    s2:refreshUIImp(0, 0, 100, 100, true) -- after input: HQ
    d.check(
        table.concat(calls, ",") == "hq,full,ui,ui,hq,hq,full,hq",
        "after a full refresh: " .. table.concat(calls, ",")
    )
    -- The test screen's hook taken off, KOReader's own handler back
    Patch.restore(UIManager, "handleInputEvent")
    Device.isPocketBook = own_pb
    d.check(HighlightColor.needsHQ(fakeScreen(false)) == false, "no HQ shim off a PocketBook")
end
