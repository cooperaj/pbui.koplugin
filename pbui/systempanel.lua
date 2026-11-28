--[[--
The PocketBook's own system panel (control_panel_mgr.app, the pulldown), opened over
KOReader as the firmware's apps open it.

libinkview exports `void OpenControlPanel(void)` (6.10, from its disassembly): it makes the
panel's app the active task if it's running (it always is), or starts it. Changes made in it
are the system's own and persist, unlike those made through the same firmware functions
from KOReader, whose Auto settings the panel puts back on exit (light.lua). It opens over
KOReader and closes back to it, and KOReader's light and dark mode follow what's changed.

The status bar's handle opens it (main.lua's showPanel), as in the firmware's reader; off a
PocketBook, the plugin's own copy of it (panel.lua) opens instead.
]]

local InkView = require("pbui/inkview")
local logger = require("logger")

local SystemPanel = {}

local function inkview()
    -- Tests give a stand-in for the firmware's function
    if SystemPanel.stand_in then return SystemPanel.stand_in end
    return InkView.load("system panel", "void OpenControlPanel(void);", { "OpenControlPanel" })
end

--- Whether the system's panel can be opened
function SystemPanel.available()
    return inkview() and true or false
end

--- Opens the system's panel over KOReader; false if it can't be
function SystemPanel.open()
    local l = inkview()
    if not l then return false end
    logger.info("pbui: opening the system panel")
    l.OpenControlPanel()
    return true
end

return SystemPanel
