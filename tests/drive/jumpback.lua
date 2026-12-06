-- The way back (BackFromLink.qml): after a jump, ↶ and the page to go back to, and ×, at
-- the bottom left; ↶ goes back, × forgets it. Quick page turns in a row keep the page they
-- started from; slow ones don't. Hidden during a search, shown after it.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local JumpBack = require("pbui/reader/jumpback")
    local ui = d.reader()
    local function state()
        return ui.pbui.state.jumpback or {}
    end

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
    d.check(
        l.back.x < 50 and l.back.y + l.back.h > require("device").screen:getHeight() - 40,
        "at the bottom left"
    )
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
    for _count = 1, 3 do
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
    d.check(
        l and l.text == "30",
        "after a pause and a turn: still ↶ 30: " .. tostring(l and l.text)
    )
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
    for _count = 1, 3 do
        ui:handleEvent(Event:new("GotoViewRel", 1))
        d.wait(JumpBack.QUICK_GAP + 0.3)
    end
    d.check(state().layout == nil, "slow turns: nothing to go back to")

    -- A search: hidden while it's on, then the way back to where it started
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local from = ui:getCurrentPage()
    require("pbui/reader/search").find(ui, "Mantua")
    d.wait(1.5)
    d.check(ui.pbui.state.search ~= nil and ui:getCurrentPage() ~= from, "searched away")
    d.check(state().layout == nil, "hidden during the search")
    d.tap(600, 300)
    d.wait(1)
    l = state().layout
    d.check(
        l and l.text == tostring(from),
        "after it: ↶ " .. tostring(from) .. ": " .. tostring(l and l.text)
    )

    -- With the book's own page numbers on: labelled as the page counter labels the page (the
    -- last label starting on it, or the one before), not by KOReader's page number. A
    -- stand-in page map: labels starting on pages 1, 3, 3 and 6, offset from where the
    -- jump starts
    local Options = require("pbui/base/options")
    local doc = ui.document
    local base = 20
    local own_labels, own_map = Options.pageLabels, doc.getPageMap
    local pm = ui.pagemap
    local own_current, own_last = pm.getCurrentPageLabel, pm.getLastPageLabel
    -- The page counter's labels too, which this book hasn't got
    pm.getCurrentPageLabel = function()
        return "x"
    end
    pm.getLastPageLabel = function()
        return "y"
    end
    Options.pageLabels = function()
        return true
    end
    doc.getPageMap = function()
        return {
            { label = "i", page = base + 1 },
            { label = "ii", page = base + 3 },
            { label = "iii", page = base + 3 },
            { label = "iv", page = base + 6 },
        }
    end
    local want = {
        [base] = tostring(base),
        [base + 1] = "i",
        [base + 2] = "i",
        [base + 3] = "iii",
        [base + 5] = "iii",
        [base + 6] = "iv",
        [base + 9] = "iv",
    }
    local wrong = {}
    for page, label in pairs(want) do
        if JumpBack.label(ui, page) ~= label then
            table.insert(wrong, page .. ": " .. JumpBack.label(ui, page))
        end
    end
    d.check(#wrong == 0, "labelled as the counter: " .. table.concat(wrong, ", "))
    ui.link:onClearLocationStack()
    JumpBack.forget(ui, true)
    ui:handleEvent(Event:new("GotoPage", base + 5))
    d.wait(1)
    for _count = 1, 3 do
        ui:handleEvent(Event:new("GotoViewRel", 1))
        d.wait(0.3)
    end
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    l = state().layout
    local kept = state().anchor_page
    d.check(
        l and kept and l.text == JumpBack.label(ui, kept) and l.text:match("^[iv]+$") ~= nil,
        "the way back labelled as the counter would label page "
            .. tostring(kept)
            .. ": "
            .. tostring(l and l.text)
    )
    Options.pageLabels, doc.getPageMap = own_labels, own_map
    pm.getCurrentPageLabel, pm.getLastPageLabel = own_current, own_last
    JumpBack.forget(ui, true)
    UIManager:setDirty(nil, "full")
end
