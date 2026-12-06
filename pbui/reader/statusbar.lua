--[[--
The system's status bar, as it shows above the reader's menu: the day and time, a handle
for the system panel, and Wi-Fi, frontlight (with an A on Auto, as the firmware's) and
battery icons. KOReader fills the screen, so the plugin draws its own.

Measured from the firmware's captures: the bar is dp(56) high with a line under it; the
time starts dp(15.6) in; the icons are the theme's, side by side, dp(15.2) from the right
edge.

The icons follow changes nothing announces (the firmware connecting or idling Wi-Fi by
itself, the battery, the frontlight): while a bar is on screen, every few seconds the
icons are looked up again, and the top window's bar repainted if they've changed. Its
owner (the screen that shows it) is what's repainted.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Light = require("pbui/device/light")
local Theme = require("pbui/base/theme")

local StatusBar = Widget:extend {
    width = nil,
    -- The handle for the system panel; screens that don't open it leave it out
    show_handle = true,
    -- The window that shows it, repainted when the icons change
    owner = nil,
}

-- Seconds between looks at the icons; tests shorten it
StatusBar.watch_seconds = 3

function StatusBar:init()
    self.dimen = Geom:new { w = self.width, h = Theme.status_bar_height + Theme.line }
    self.handle_icon = self.show_handle and Icons.widget("pbui_panel_open") or nil
end

-- The area to tap to open the system panel, relative to the bar
function StatusBar:getHandleArea()
    local w = Theme.dp(80)
    return Geom:new {
        x = math.floor((self.width - w) / 2),
        y = 0,
        w = w,
        h = Theme.status_bar_height,
    }
end

local function batteryIcon()
    local powerd = Device:getPowerDevice()
    if Device:hasBattery() then
        if powerd:isCharging() then return "batery_charging" end
        local level = math.floor((powerd:getCapacity() + 5) / 10) * 10
        return "batery_" .. math.max(0, math.min(100, level))
    end
end

-- On a PocketBook, as the firmware's bar: Wi-Fi on in the system panel but not connected
-- (the radio idles until something connects) is the outlined icon
local function wifiIcon()
    if not Device:hasWifiToggle() then return nil end
    local NetworkMgr = require("ui/network/manager")
    if NetworkMgr:isWifiOn() then
        -- KOReader doesn't know the signal strength, so connected shows full bars
        return NetworkMgr:isConnected() and "wifi_4" or "wifi_0"
    end
    local NetAgent = require("pbui/device/netagent")
    if NetAgent.available() and NetAgent.switchKnown() then return "wifi_sleep" end
end

local function frontlightIcon()
    if Device:hasFrontlight() and Device:getPowerDevice():isFrontlightOn() then
        return Light.isStatusAuto() and "panel_lamp_auto" or "panel_lamp"
    end
end

local function iconNames()
    return { batteryIcon(), frontlightIcon(), wifiIcon() }
end

local function iconsKey(names)
    return table.concat({ names[1] or "", names[2] or "", names[3] or "" }, " ")
end

local painted = setmetatable({}, { __mode = "k" }) -- the bars drawn, and what they showed
local watching = false

local function watch()
    watching = false
    local top = UIManager:getTopmostVisibleWidget()
    local now = iconsKey(iconNames())
    local any = false
    for bar, key in pairs(painted) do
        if bar.owner and UIManager:isWidgetShown(bar.owner) then
            any = true
            if bar.owner == top and now ~= key then
                -- Asked once: a bar its owner no longer paints isn't asked again
                painted[bar] = now
                UIManager:setDirty(bar.owner, function()
                    return "ui", bar.dimen
                end)
            end
        else
            painted[bar] = nil
        end
    end
    if any then
        watching = true
        UIManager:scheduleIn(StatusBar.watch_seconds, watch)
    end
end

function StatusBar:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local h = Theme.status_bar_height
    Draw.fill(bb, x, y, self.width, h, Theme.WHITE)
    Draw.fill(bb, x, y + h, self.width, Theme.line, Theme.BLACK)

    local time = TextWidget:new {
        text = os.date("%a %H:%M"),
        face = Theme.face("body"),
    }
    local tsize = time:getSize()
    time:paintTo(bb, x + Theme.dp(15.6), y + math.floor((h - tsize.h) / 2))
    time:free()

    if self.handle_icon then
        local isize = self.handle_icon:getSize()
        self.handle_icon:paintTo(
            bb,
            x + math.floor((self.width - isize.w) / 2),
            y + math.floor((h - isize.h) / 2)
        )
    end

    local right = x + self.width - Theme.dp(15.2)
    local names = iconNames()
    if self.owner then
        painted[self] = iconsKey(names)
        if not watching then
            watching = true
            UIManager:scheduleIn(StatusBar.watch_seconds, watch)
        end
    end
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
