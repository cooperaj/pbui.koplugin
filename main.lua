--[[--
PocketBook UI: makes KOReader's reading view look and work like PocketBook's own reader.

@module koplugin.pbui
--]]

local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local _ = require("gettext")

-- The plugin's folder is only on package.path while this file loads, so every module of
-- its own is required here, up front
local Menu = require("pbui/menu")
local Theme = require("pbui/theme")

local PBUI = WidgetContainer:extend{
    name = "pbui",
    is_doc_only = true, -- only the reader, not the file manager
}

-- The middle of the page opens the menu, as in the firmware's reader. Taps further out
-- still turn pages.
local MENU_ZONE = { ratio_x = 1/4, ratio_y = 1/8, ratio_w = 1/2, ratio_h = 3/4 }

function PBUI:init()
    logger.info("pbui: loaded, dp scale", Theme.dp_scale)
end

-- KOReader's menu registers its tap zone when the book is ready and again when the screen
-- changes size; this runs after it each time. Taking over its id, rather than adding a
-- zone, keeps links and highlights (which override it) working in the middle of the page.
function PBUI:registerZones()
    if not self.ui.registerTouchZones then return end
    self.ui:registerTouchZones({
        {
            id = "readermenu_tap",
            ges = "tap",
            screen_zone = MENU_ZONE,
            overrides = { "tap_forward", "tap_backward" },
            handler = function() return self:showMenu() end,
        },
    })
end

function PBUI:onReaderReady()
    self:registerZones()
end

function PBUI:onSetDimensions()
    Theme.reset()
    if self.menu then
        self.menu:onClose()
        self.menu = nil
    end
    self:registerZones()
end

function PBUI:showMenu()
    self.menu = Menu:new{
        ui = self.ui,
        on_unavailable = function()
            UIManager:show(InfoMessage:new{ text = _("Not available yet."), timeout = 2 })
        end,
    }
    self.menu:show()
    return true
end

return PBUI
