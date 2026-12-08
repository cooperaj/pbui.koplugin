-- Closing the menu refreshes both panels together, in one refresh
return function(d)
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end

    d.tap(632, 840)
    d.wait(1)
    local menu = top()
    d.check(menu.top_rect and menu.bottom_rect, "the menu is up")

    -- KOReader doesn't merge refreshes that don't overlap, so the bottom panel's would go after
    -- the top's if each asked its own.
    local regions = {}
    local own = UIManager.setDirty
    UIManager.setDirty = function(um, widget, mode, region, ...)
        if widget == nil and region then regions[#regions + 1] = region end
        return own(um, widget, mode, region, ...)
    end
    menu:onClose()
    UIManager.setDirty = own
    d.wait(1)

    d.check(#regions == 1, "one refresh on close: " .. #regions)
    local r = regions[1]
    d.check(
        r and r:contains(menu.top_rect) and r:contains(menu.bottom_rect),
        "over both panels: " .. tostring(r)
    )
    d.check(not UIManager:isWidgetShown(menu), "the menu is closed")
end
