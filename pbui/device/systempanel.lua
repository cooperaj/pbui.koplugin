--[[--
The PocketBook's own system panel (control_panel_mgr.app, the pulldown), opened over KOReader
through libinkview's OpenControlPanel; PluginShare.pbui_system_panel_open is set while it's open.
Detail: SilverBullet Projects/pbui/Device integration (System panel)
]]

local Device = require("device")
local InkView = require("pbui/base/inkview")
local Options = require("pbui/base/options")
local PluginShare = require("pluginshare")
local _ = require("pbui/base/l10n")
local logger = require("logger")

local SystemPanel = {}

local function inkview()
    -- Tests give a stand-in for the firmware's function
    if SystemPanel.stand_in then return SystemPanel.stand_in end
    return InkView.load("system panel", "void OpenControlPanel(void);")
end

--- Opens the system's panel over KOReader; false if it can't be
function SystemPanel.open()
    local library = inkview()
    if not library then return false end
    logger.info("pbui: opening the system panel")
    PluginShare.pbui_system_panel_open = true
    library.OpenControlPanel()
    return true
end

--- Whether it's open (KOReader's in the background behind it)
function SystemPanel.isOpen()
    return PluginShare.pbui_system_panel_open == true
end

--- KOReader is back in front: the panel has closed
function SystemPanel.closed()
    PluginShare.pbui_system_panel_open = nil
end

--- The setting for using the plugin's copy of the panel, offered on a PocketBook with
--- KOReader's debug logging on
function SystemPanel.setting()
    return {
        id = "own_panel",
        text = _("Use the plugin's own panel"),
        explanation = _(
            "For testing: the status bar's handles open the plugin's copy of the panel instead of the PocketBook's own. Its changes don't persist the way the PocketBook's do." -- luacheck: ignore 631
        ),
        get = Options.ownPanel,
        set = Options.setOwnPanel,
        available = function()
            -- The stand-in is the tests' firmware
            return (Device:isPocketBook() or SystemPanel.stand_in ~= nil)
                and G_reader_settings:isTrue("debug")
        end,
    }
end

return SystemPanel
