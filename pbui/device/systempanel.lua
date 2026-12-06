--[[--
The PocketBook's own system panel (control_panel_mgr.app, the pulldown), opened over KOReader
through libinkview's OpenControlPanel; PluginShare.pbui_system_panel_open is set while it's open.
Detail: SilverBullet Projects/pbui/Device integration (System panel)
]]

local InkView = require("pbui/base/inkview")
local PluginShare = require("pluginshare")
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

return SystemPanel
