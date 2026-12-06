-- On a PocketBook the status bars' handles open the firmware's own panel (systempanel.lua),
-- with a stand-in for the firmware's OpenControlPanel here, not the plugin's copy. KOReader's
-- own way to its menu, a tap at the top of the page (or a swipe down), opens the plugin's
-- KOReader settings, which the copy's gear opened.
return function(d)
    local UIManager = require("ui/uimanager")
    local SystemPanel = require("pbui/device/systempanel")
    local _ = require("gettext")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local opened = 0
    SystemPanel.stand_in = {
        OpenControlPanel = function()
            opened = opened + 1
        end,
    }

    d.tap(632, 840)
    d.wait(0.5)
    local menu = top()
    d.check(menu.name == "pbui_menu", "the menu opened")
    d.tap(632, 60) -- the handle in the menu's status bar
    d.wait(0.5)
    d.check(
        opened == 1 and top().name ~= "pbui_panel",
        "the firmware's panel, not the copy: " .. tostring(top().name)
    )
    -- Open, its Suspend isn't a sleep (for the BookOrbit Wi-Fi patch); back in front, it's closed
    local PluginShare = require("pluginshare")
    d.check(PluginShare.pbui_system_panel_open == true, "the panel's marked open")
    UIManager:broadcastEvent(require("ui/event"):new("Resume"))
    d.wait(0.5)
    d.check(PluginShare.pbui_system_panel_open == nil, "and closed on Resume")

    menu:onClose()
    d.wait(0.5)

    -- KOReader's own way to its menu, a tap at the top of the page: the plugin's KOReader
    -- settings instead, not KOReader's menu or its bottom settings bar
    d.check(not require("pbui/base/options").statusBar(), "no status bar over the top of the page")
    d.tap(632, 40) -- KOReader's top zone: the middle half across, the top fifth
    d.wait(1)
    d.check(
        top().name == "pbui_settings",
        "a tap at the top: KOReader's settings: " .. tostring(top().name)
    )
    d.shot("systempanel-top-tap")
    -- Its status bar has the handle, to the system panel; no Device settings row (the system
    -- panel's gear is the way there)
    local settings = top()
    local handle = settings.status_bar:getHandleArea()
    d.check(settings.status_bar.show_handle, "the settings' status bar has the handle")
    for _i, item in ipairs(settings.pages[1].items) do
        d.check(item.text ~= _("Device settings"), "no Device settings row")
    end
    local before = opened
    d.tap(handle.x + handle.w / 2, handle.y + handle.h / 2)
    d.wait(0.5)
    d.check(opened == before + 1 and top() == settings, "its handle opens the system panel")
    top():close()
    d.wait(0.5)
    -- A swipe down from the top too, with KOReader set to open its menu by swipe
    local menu_module = d.reader().menu
    local activation = menu_module.activation_menu
    menu_module.activation_menu = "swipe"
    d.check(menu_module:onTapShowMenu {} == nil, "a tap does nothing when set to swipes")
    d.check(menu_module:onSwipeShowMenu { direction = "north" } == nil, "nor a swipe up")
    d.check(
        menu_module:onSwipeShowMenu { direction = "south" } and top().name == "pbui_settings",
        "a swipe down: KOReader's settings"
    )
    top():close()
    d.wait(0.5)
    menu_module.activation_menu = activation
    d.check(top() == d.reader(), "nothing else left open")

    SystemPanel.stand_in = nil
end
