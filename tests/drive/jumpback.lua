-- The way back (BackFromLink.qml): after a jump, ↶ and the page to go back to, and ×, at
-- the bottom left; ↶ goes back, × forgets it. Quick page turns in a row keep the page they
-- started from; slow ones don't. Hidden during a search, shown after it.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local JumpBack = require("pbui/jumpback")
    local ui = d.reader()
    local function state() return ui.pbui_jumpback or {} end

    ui.link:onClearLocationStack()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    d.check(state().layout == nil, "nothing to go back to yet")

    -- A jump away, as a link or the contents make one
    ui.link:addCurrentLocationToStack()
    ui:handleEvent(Event:new("GotoPage", 60))
    d.wait(1)
    local l = state().layout
    d.check(l and l.text == "12", "↶ 12: " .. tostring(l and l.text))
    d.check(l.back.x < 50 and l.back.y + l.back.h > require("device").screen:getHeight() - 40, "at the bottom left")
    -- Drawn whole, over the page counter's strip: the bottom border is there
    local Screen = require("device").screen
    local dark = Screen.bb:getPixel(l.back.x + 20, l.back.y + l.back.h - 2):getColor8().a < 128
    d.check(dark, "the bottom border drawn, not covered by the counter's strip")
    d.shot("jumpback")
    d.tap(l.back.x + l.back.w / 2, l.back.y + l.back.h / 2)
    d.wait(1)
    d.check(ui:getCurrentPage() == 12, "back on page 12: " .. ui:getCurrentPage())
    d.check(state().layout == nil, "and the buttons gone")

    -- Quick turns: the page they started from
    ui:handleEvent(Event:new("GotoPage", 30))
    d.wait(2)
    for _ = 1, 3 do
        ui:handleEvent(Event:new("GotoViewRel", 1))
        d.wait(0.4)
    end
    d.wait(0.5)
    l = state().layout
    d.check(l and l.text == "30", "three quick turns: ↶ 30: " .. tostring(l and l.text))
    -- Once shown, it keeps that page: a pause and another turn, or a jump, don't change it
    d.wait(JumpBack.QUICK_GAP + 0.5)
    ui:handleEvent(Event:new("GotoViewRel", 1))
    d.wait(1)
    l = state().layout
    d.check(l and l.text == "30", "after a pause and a turn: still ↶ 30: " .. tostring(l and l.text))
    ui.link:addCurrentLocationToStack()
    ui:handleEvent(Event:new("GotoPage", 80))
    d.wait(1)
    l = state().layout
    d.check(l and l.text == "30", "after another jump: still ↶ 30: " .. tostring(l and l.text))
    -- × forgets it
    d.tap(l.close.x + l.close.w / 2, l.close.y + l.close.h / 2)
    d.wait(1)
    d.check(state().layout == nil and #ui.link.location_stack == 0, "× forgets it")

    -- Slow turns: nothing kept
    for _ = 1, 3 do
        ui:handleEvent(Event:new("GotoViewRel", 1))
        d.wait(JumpBack.QUICK_GAP + 0.3)
    end
    d.check(state().layout == nil, "slow turns: nothing to go back to")

    -- A search: hidden while it's on, then the way back to where it started
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local from = ui:getCurrentPage()
    require("pbui/search").find(ui, "Mantua")
    d.wait(1.5)
    d.check(ui.pbui_search ~= nil and ui:getCurrentPage() ~= from, "searched away")
    d.check(state().layout == nil, "hidden during the search")
    d.tap(600, 300)
    d.wait(1)
    l = state().layout
    d.check(l and l.text == tostring(from), "after it: ↶ " .. tostring(from) .. ": " .. tostring(l and l.text))
    UIManager:setDirty(nil, "full")
end
