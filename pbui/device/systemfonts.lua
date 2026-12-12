--[[--
The firmware's fonts, for its look: KOReader loads them only with "Enable system fonts" on, so
the plugin asks, once each time KOReader starts, to turn it on and restart.
Detail: SilverBullet Projects/pbui/Device integration (Light and fonts)
]]

local ConfirmBox = require("ui/widget/confirmbox")
local Event = require("ui/event")
local Theme = require("pbui/base/theme")
local UIManager = require("ui/uimanager")
local _ = require("pbui/base/l10n")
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
