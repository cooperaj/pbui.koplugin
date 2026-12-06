--[[--
The system panel's round buttons, as KOReader actions.

The firmware's panel shows five, chosen under ··· > Customize controls, with Wi-Fi,
Bluetooth, DARKmode, Flight Mode and Sync to start with. KOReader has no Bluetooth or
flight mode, so the defaults here swap those for G-Sensor and Search, both choices the
firmware offers too. Sync runs every sync KOReader's plugins offer (sync.lua). Each uses the theme's
icons for the firmware's button of that name: the plain one when off, the "_f" one (white on a black
circle) when on.

A shortcut: id, title, icon, icon_on, and functions of the reader taking the ReaderUI:
available(ui), state(ui) (on or off; nil for actions without one) and run(ui, panel).
]]

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local NetworkMgr = require("ui/network/manager")
local Sync = require("pbui/device/sync")

local Shortcuts = {}

Shortcuts.all = {
    {
        id = "wifi",
        title = _("Wi-Fi"),
        icon = "ctrl_panel_wifi",
        icon_on = "ctrl_panel_wifi_f",
        available = function()
            return Device:hasWifiToggle()
        end,
        state = function()
            return NetworkMgr:isWifiOn()
        end,
        run = function()
            UIManager:broadcastEvent(Event:new("ToggleWifi"))
        end,
    },
    {
        id = "night_mode",
        title = _("DARKmode"),
        icon = "ctrl_panel_night_mode",
        icon_on = "ctrl_panel_night_mode_f",
        available = function()
            return true
        end,
        state = function()
            return G_reader_settings:isTrue("night_mode")
        end,
        run = function()
            UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        end,
    },
    {
        id = "gsensor",
        title = _("G-Sensor"),
        icon = "ctrl_panel_auto_rotate",
        icon_on = "ctrl_panel_auto_rotate_f",
        available = function()
            return Device:hasGSensor()
        end,
        state = function()
            return not G_reader_settings:isTrue("input_ignore_gsensor")
        end,
        run = function()
            UIManager:broadcastEvent(Event:new("ToggleGSensor"))
        end,
    },
    {
        id = "search",
        title = _("Search"),
        icon = "ctrl_panel_search",
        icon_on = "ctrl_panel_search_f",
        available = function(ui)
            return ui.search ~= nil
        end,
        run = function(ui, panel)
            panel:closeAll()
            ui:handleEvent(Event:new("ShowFulltextSearchInput"))
        end,
    },
    {
        id = "sync",
        title = _("Sync"),
        icon = "ctrl_panel_sync",
        icon_on = "ctrl_panel_sync_f",
        -- Every sync KOReader's plugins offer (see sync.lua)
        available = function(ui)
            return Sync.canSync(ui)
        end,
        run = function(ui, panel)
            panel:closeAll()
            Sync.run(ui)
        end,
    },
}

--- The shortcuts to show, in order: the defaults this device and reader can use.
function Shortcuts.forReader(ui)
    local list = {}
    for _i, s in ipairs(Shortcuts.all) do
        if s.available(ui) then table.insert(list, s) end
    end
    return list
end

return Shortcuts
