-- The status bar's icons following changes nothing announces (statusbar.lua): Wi-Fi
-- connecting by itself, here a stand-in for KOReader's isWifiOn. The top screen's bar is
-- repainted once the icons change, once, and not while they don't.
return function(d)
    local UIManager = require("ui/uimanager")
    local NetworkMgr = require("ui/network/manager")
    local StatusBar = require("pbui/reader/statusbar")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end

    StatusBar.watch_seconds = 0.3
    local saved_on, saved_connected = NetworkMgr.isWifiOn, NetworkMgr.isConnected
    local on = false
    NetworkMgr.isWifiOn = function()
        return on
    end
    NetworkMgr.isConnected = function()
        return on
    end

    -- The settings screen, through the panel
    d.tap(632, 840)
    d.tap(632, 60)
    d.wait(0.5)
    local panel = top()
    d.tap(panel.header.settings.x + 50, panel.header.settings.y + 50)
    d.wait(0.5)
    local s = top()
    d.check(s.name == "pbui_settings", "settings open")

    local repaints = 0
    local setDirty = UIManager.setDirty
    UIManager.setDirty = function(self, widget, ...)
        if widget == s then
            local region = select(1, ...)
            local _x, rect = (type(region) == "function" and region or function() end)()
            if rect and rect.y == 0 and rect.h == s.status_bar.dimen.h then
                repaints = repaints + 1
            end
        end
        return setDirty(self, widget, ...)
    end

    d.wait(1)
    d.check(repaints == 0, "nothing changed, nothing repainted")
    on = true
    d.wait(0.8)
    d.check(repaints == 1, "Wi-Fi connected by itself: the bar repainted (" .. repaints .. ")")
    d.wait(1)
    d.check(repaints == 1, "and only once")
    on = false
    d.wait(0.8)
    d.check(repaints == 2, "and again once it's gone (" .. repaints .. ")")

    UIManager.setDirty = setDirty
    NetworkMgr.isWifiOn, NetworkMgr.isConnected = saved_on, saved_connected
    StatusBar.watch_seconds = 3
    s:close()
    d.wait(0.3)
end
