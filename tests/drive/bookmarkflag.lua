-- A bookmarked page shows the theme's bmk_flag in the top-right corner, dp(7) in, at its own size,
-- below the status bar while that's shown.
return function(d)
    local Event = require("ui/event")
    local Icons = require("pbui/base/icons")
    local Options = require("pbui/base/options")
    local Screen = require("device").screen
    local UIManager = require("ui/uimanager")
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    -- On the reader itself: through the proxy, handleEvent would find no modules
    local function toggle()
        d.reader():handleEvent(Event:new("ToggleBookmark"))
    end

    Options.setStatusBar(false)
    ui.pbui.page_lines:relayout()
    d.wait(2)
    if ui.view.dogear_visible then toggle() end
    d.wait(1)
    toggle()
    UIManager:setDirty(ui.dialog, "full")
    d.wait(2)
    d.check(ui.view.dogear_visible, "page bookmarked")
    local size = Icons.widget("bmk_flag"):getSize()
    local r = ui.view.dogear:getRefreshRegion()
    d.check(
        r.x == Screen:getWidth() - require("pbui/base/theme").dp(7) - size.w
            and r.y == 0
            and r.w == size.w
            and r.h == size.h,
        "flag in the corner at its own size",
        r
    )
    d.shot("bookmark-flag")

    Options.setStatusBar(true)
    ui.pbui.page_lines:relayout()
    d.wait(2)
    UIManager:setDirty(ui.dialog, "full")
    d.wait(1)
    r = ui.view.dogear:getRefreshRegion()
    d.check(r.y == ui.pbui.page_lines:topHeight(), "flag below the status bar", r)
    d.shot("bookmark-flag-statusbar")

    -- Back as it was
    toggle()
    Options.setStatusBar(false)
    ui.pbui.page_lines:relayout()
    d.wait(2)
    d.check(not ui.view.dogear_visible, "bookmark removed")
end
