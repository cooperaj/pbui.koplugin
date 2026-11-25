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
local DisplayTab = require("pbui/sheet_display")
local FontTab = require("pbui/sheet_font")
local Menu = require("pbui/menu")
local PageTab = require("pbui/sheet_page")
local RotateTab = require("pbui/sheet_rotate")
local Sheet = require("pbui/sheet")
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
    -- The Rotate sheet stays open as the screen turns
    if self.sheet then self.sheet:relayout() end
end

function PBUI:showMenu()
    self.menu = Menu:new{
        ui = self.ui,
        on_unavailable = function()
            UIManager:show(InfoMessage:new{ text = _("Not available yet."), timeout = 2 })
        end,
        open_sheet = function(kind) self:showSheet(kind) end,
    }
    self.menu:show()
    return true
end

--- The Settings ("settings") or Rotate ("rotate") sheet.
function PBUI:showSheet(kind)
    local tabs
    if kind == "rotate" then
        tabs = { RotateTab:new(self.ui) }
    else
        tabs = { PageTab:new(self.ui), FontTab:new(self.ui), DisplayTab:new(self.ui) }
    end
    self.sheet = Sheet:new{
        ui = self.ui,
        tabs = tabs,
        underline = kind == "rotate" and 2 or 4,
        landscape_height = kind == "rotate" and 229 or 277,
        on_close = function() self.sheet = nil end,
    }
    self.sheet:show()
end

return PBUI
