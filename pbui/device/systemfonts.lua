--[[--
The firmware's fonts, for its look: KOReader loads them from /ebrmain/fonts only with its
"Enable system fonts" setting on (the reader menu's Font → Font settings), which is off on
a new install. Without it the plugin uses KOReader's Noto Sans (theme.lua), and asks, once
each time KOReader starts, to turn the setting on and restart, as KOReader's own menu item
does.
]]

local ConfirmBox = require("ui/widget/confirmbox")
local Event = require("ui/event")
local Theme = require("pbui/base/theme")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local logger = require("logger")

local SystemFonts = {}

local asked = false

function SystemFonts.offer()
    if asked or not Theme.needs_system_fonts then return end
    asked = true
    UIManager:show(ConfirmBox:new {
        text = _(
            "PocketBook UI uses your PocketBook's own fonts, to look like its reader. KOReader needs its system fonts setting on to use them.\n\nEnable system fonts and restart KOReader?" -- luacheck: ignore 631
        ),
        ok_text = _("Enable and restart"),
        ok_callback = function()
            logger.info("pbui: system fonts enabled, restarting")
            G_reader_settings:saveSetting("system_fonts", true)
            -- What KOReader's "Restart now" sends (UIManager:askForRestart())
            UIManager:broadcastEvent(Event:new("Restart"))
        end,
    })
end

return SystemFonts
