-- The menu's slider goes to the page where it's let go, however the drag ends.
-- Run at the captures' size, 1264x1680 (the default).
return function(d)
    local ui = d.reader()
    local function page()
        return ui:getCurrentPage()
    end
    local count = ui.document:getPageCount()
    local function near(p, target, what)
        d.check(
            math.abs(p - target) <= count * 0.02,
            what .. ": page " .. p .. ", expected about " .. target
        )
    end
    -- The track runs from x = 100 to 1164 (the pointer's centre at either end)
    local function xFor(fraction)
        return 100 + fraction * 1064
    end
    local y = 1553

    d.tap(632, 840)
    d.pan(xFor(0.1), y, xFor(0.5), y)
    near(page(), 1 + 0.5 * (count - 1), "pan and release")

    d.swipe(xFor(0.5), y, xFor(0.8), y, 3)
    near(page(), 1 + 0.8 * (count - 1), "pans then a swipe")

    d.swipe(xFor(0.8), y, xFor(0.3), y)
    near(page(), 1 + 0.3 * (count - 1), "a swipe alone")

    d.hold_drag(xFor(0.3), y, xFor(0.6), y)
    near(page(), 1 + 0.6 * (count - 1), "hold, drag, release")

    d.tap(xFor(0.2), y)
    near(page(), 1 + 0.2 * (count - 1), "tap on the track")

    -- A backlog of pans: the panel is drawn a few times at most, at the last position,
    -- and nothing is left to play out after the release
    local UIManager = require("ui/uimanager")
    local menu
    for _index, win in ipairs(UIManager._window_stack) do
        if win.widget.name == "pbui_menu" then menu = win.widget end
    end
    local paints = 0
    local paintTo = menu.paintTo
    menu.paintTo = function(...)
        paints = paints + 1
        return paintTo(...)
    end
    d.burst(xFor(0.2), y, xFor(0.9), y, 100)
    d.wait(0.3)
    d.check(paints <= 3, "a burst of 100 pans drew the panel " .. paints .. " times")
    d.check(math.abs(menu.drag_x - xFor(0.9)) <= 1, "the bar is at the last pan")
    d.release(xFor(0.9), y)
    near(page(), 1 + 0.9 * (count - 1), "release after a burst")
    paints = 0
    d.wait(0.5)
    d.check(paints == 0, "nothing drawn after the release settled (" .. paints .. ")")
    menu.paintTo = paintTo
end
