--[[--
The system's status bar, as it shows above the reader's menu: the day and time, a handle
for the system panel, and Wi-Fi, frontlight (with an A on Auto, as the firmware's) and
battery icons. KOReader fills the screen, so the plugin draws its own.

Measured from the firmware's captures: the bar is dp(56) high with a line under it; the
time starts dp(15.6) in; the icons are the theme's, side by side, dp(15.2) from the right
edge.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local TextWidget = require("ui/widget/textwidget")
local Widget = require("ui/widget/widget")

local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Light = require("pbui/light")
local Theme = require("pbui/theme")

local StatusBar = Widget:extend{
    width = nil,
    -- The handle for the system panel; screens that don't open it leave it out
    show_handle = true,
}

function StatusBar:init()
    self.dimen = Geom:new{ w = self.width, h = Theme.status_bar_height + Theme.line }
    self.handle_icon = self.show_handle and Icons.widget("pbui_panel_open") or nil
end

-- The area to tap to open the system panel, relative to the bar
function StatusBar:getHandleArea()
    local w = Theme.dp(80)
    return Geom:new{ x = math.floor((self.width - w) / 2), y = 0, w = w, h = Theme.status_bar_height }
end

local function batteryIcon()
    local powerd = Device:getPowerDevice()
    if Device:hasBattery() then
        if powerd:isCharging() then return "batery_charging" end
        local level = math.floor((powerd:getCapacity() + 5) / 10) * 10
        return "batery_" .. math.max(0, math.min(100, level))
    end
end

local function wifiIcon()
    if not Device:hasWifiToggle() then return nil end
    local NetworkMgr = require("ui/network/manager")
    if not NetworkMgr:isWifiOn() then return nil end
    -- KOReader doesn't know the signal strength, so connected shows full bars
    return NetworkMgr:isConnected() and "wifi_4" or "wifi_0"
end

local function frontlightIcon()
    if Device:hasFrontlight() and Device:getPowerDevice():isFrontlightOn() then
        return Light.isStatusAuto() and "panel_lamp_auto" or "panel_lamp"
    end
end

function StatusBar:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local h = Theme.status_bar_height
    Draw.fill(bb, x, y, self.width, h, Theme.WHITE)
    Draw.fill(bb, x, y + h, self.width, Theme.line, Theme.BLACK)

    local time = TextWidget:new{
        text = os.date("%a %H:%M"),
        face = Theme.face("body"),
    }
    local tsize = time:getSize()
    time:paintTo(bb, x + Theme.dp(15.6), y + math.floor((h - tsize.h) / 2))
    time:free()

    if self.handle_icon then
        local isize = self.handle_icon:getSize()
        self.handle_icon:paintTo(bb, x + math.floor((self.width - isize.w) / 2), y + math.floor((h - isize.h) / 2))
    end

    local right = x + self.width - Theme.dp(15.2)
    local names = { batteryIcon(), frontlightIcon(), wifiIcon() }
    for i = 1, 3 do
        local icon = names[i] and Icons.widget(names[i])
        if icon then
            local isize = icon:getSize()
            right = right - isize.w
            icon:paintTo(bb, right, y + math.floor((h - isize.h) / 2))
        end
    end
end

return StatusBar
