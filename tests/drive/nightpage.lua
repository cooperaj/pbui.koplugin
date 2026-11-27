-- The page onto the screen in night mode through C (nightpage.lua): drawn into a buffer
-- like the Era Color's screen (RGB24, flagged inverted), through Draw.blitFrom with the same
-- pixels as KOReader's own per-pixel copy; and a page turned in night mode shows dark. (Not
-- timed: on a PC, LuaJIT makes KOReader's per-pixel copy fast too; it's the device's ARM
-- build that's slow.)
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local NightPage = require("pbui/nightpage")
    local CreDocument = require("document/credocument")
    local Screen = require("device").screen
    local Draw = require("pbui/draw")
    local through = 0
    local own_blit = Draw.blitFrom
    Draw.blitFrom = function(...) through = through + 1 return own_blit(...) end
    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    d.check(NightPage.own_draw ~= nil and CreDocument.drawCurrentView ~= NightPage.own_draw, "installed")

    local doc, rect = ui.document, ui.view.visible_area
    local w, h = rect.w, rect.h
    local function draw(f)
        local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BBRGB24)
        bb:fill(Blitbuffer.COLOR_WHITE)
        bb:setInverse(1)
        f(doc, bb, 0, 0, rect)
        return bb
    end
    local ours = draw(CreDocument.drawCurrentView)
    d.check(through == 1, "through Draw.blitFrom: " .. through)
    Draw.blitFrom = own_blit
    local own = draw(NightPage.own_draw)
    d.check(doc.buffer and doc.buffer:getType() ~= Blitbuffer.TYPE_BBRGB24,
        "the page's buffer another type than the screen's: " .. tostring(doc.buffer and doc.buffer:getType()))
    local diff, dark = 0, 0
    for y = 0, h - 1, 3 do
        for x = 0, w - 1, 3 do
            local a, b = ours:getPixel(x, y):getColorRGB24(), own:getPixel(x, y):getColorRGB24()
            if a.r ~= b.r or a.g ~= b.g or a.b ~= b.b then diff = diff + 1 end
            if a.r > 128 then dark = dark + 1 end
        end
    end
    d.check(diff == 0, "the same pixels as KOReader's copy (" .. diff .. " differ)")
    d.check(ours:getInverse() == 1 and dark > 0, "the screen still flagged, text on it")
    ours:free()
    own:free()

    -- A page turned in night mode: the page's white shows dark
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    ui:handleEvent(Event:new("GotoViewRel", 1))
    d.wait(1)
    local px = Screen.bb:getPixel(5, math.floor(Screen:getHeight() / 2)):getColor8().a
    d.check(Screen.bb:getInverse() == 1 and px == 255, "night mode: the margin's white stored white, shown dark")
    d.shot("nightpage")
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
end
