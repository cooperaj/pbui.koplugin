--[[--
A sheet over the bottom of the page, as the firmware's reader shows its Settings and Rotate:
a row of icon tabs between two lines, the chosen one also showing its name over a thick
line, and the chosen tab's controls beneath. The page stays visible above it and changes
as the settings do; a tap on it closes the sheet.

Layout from the firmware's ReadingSettingsTabs.qml, ResizableTabButton.qml and
RotateGSensor.qml. Both sheets are dp(277) high; Rotate is dp(229) in landscape.

Tabs are objects (see sheet_page.lua and the others) with:

    id, icon, label
    tab:layout(rect)          -- the area under the tabs
    tab:paintTo(bb)
    tab:onTap(pos), tab:onSwipe(ges), tab:onPan(ges), tab:onPanRelease(ges)  -- optional
    tab.sheet                 -- set to the sheet, for sheet:redraw() and sheet:press()
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/draw")
local Theme = require("pbui/theme")

local dp = Theme.dp

local Sheet = InputContainer:extend{
    name = "pbui_sheet",
    ui = nil,
    tabs = nil,
    -- The thick line under the chosen tab: dp(4) in Settings, dp(2) in Rotate
    underline = 4,
    -- Heights in dp: Rotate is lower in landscape
    height = 277,
    landscape_height = 277,
    on_close = nil,
}

function Sheet:init()
    self.covers_fullscreen = false
    self.current = self.current or 1
    for _, tab in ipairs(self.tabs) do tab.sheet = self end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self:layout()
end

function Sheet:layout()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    local range = self.dimen
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = range } },
        Hold = { GestureRange:new{ ges = "hold", range = range } },
        Pan = { GestureRange:new{ ges = "pan", range = range } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = range } },
        Swipe = { GestureRange:new{ ges = "swipe", range = range } },
        HoldPan = { GestureRange:new{ ges = "hold_pan", range = range } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = range } },
    }

    local icon = Theme.icon_size
    local top = h - dp(w > h and self.landscape_height or self.height)
    self.rect = Geom:new{ x = 0, y = top, w = w, h = h - top }
    -- The tabs' row: icon high plus room for the line under the chosen one, which runs
    -- along the bottom of the tab's icon, over the line beneath the row
    local margin = dp(4)
    self.row = Geom:new{ x = 0, y = top + Theme.line, w = w, h = icon + margin }
    local tab_y = self.row.y + math.floor(margin / 2)
    self.bottom_line_y = self.row.y + self.row.h - margin + margin % 2
    self.body = Geom:new{ x = 0, y = self.bottom_line_y + Theme.line, w = w, h = h - self.bottom_line_y - Theme.line }

    -- Each tab is its icon and an offset; the chosen one adds its name (dp(3) after the
    -- icon, which the firmware leaves out of the tab's width)
    local x = dp(20)
    local face = Theme.face("body", true)
    for i, tab in ipairs(self.tabs) do
        local tw = icon + dp(20)
        if i == self.current then
            tab.label_w = Draw.textWidth(tab.label, face)
            tw = tw + tab.label_w
        end
        tab.button = Geom:new{ x = x, y = tab_y, w = tw, h = icon }
        x = x + tw
    end
    self.tabs[self.current]:layout(self.body)
end

-- Painting ------------------------------------------------------------------------------

function Sheet:paintTabs(bb)
    local w = self.rect.w
    Draw.fill(bb, 0, self.rect.y, w, self.body.y - self.rect.y, Theme.WHITE)
    local icon = Theme.icon_size
    local face = Theme.face("body", true)
    for i, tab in ipairs(self.tabs) do
        local b = tab.button
        Draw.icon(bb, tab.icon, Geom:new{ x = b.x, y = b.y, w = icon, h = icon })
        if i == self.current then
            Draw.text(bb, tab.label, face, Geom:new{ x = b.x + icon + dp(3), y = b.y, w = tab.label_w, h = icon }, "left")
        end
    end
    -- The lines over the icons' white edges, then the chosen tab's line over them
    Draw.fill(bb, 0, self.rect.y, w, Theme.line, Theme.BLACK)
    Draw.fill(bb, 0, self.bottom_line_y, w, Theme.line, Theme.BLACK)
    local b = self.tabs[self.current].button
    local lh = dp(self.underline)
    lh = lh + lh % 2
    bb:paintRoundedRect(b.x, b.y + b.h - lh, b.w, lh, Theme.BLACK, math.floor(lh / 2))
end

function Sheet:paintTo(bb, x, y)
    Draw.fill(bb, self.body.x, self.body.y, self.body.w, self.body.h, Theme.WHITE)
    self.tabs[self.current]:paintTo(bb)
    self:paintTabs(bb)
end

-- Showing and closing -------------------------------------------------------------------

function Sheet:show()
    UIManager:show(self)
    UIManager:setDirty(nil, "ui", self.rect)
end

function Sheet:onClose()
    self:cancel()
    UIManager:close(self)
    UIManager:setDirty(nil, "ui", self.rect)
    if self.on_close then self.on_close() end
    return true
end

--- Redraws the sheet, or part of it.
function Sheet:redraw(rect, mode)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.rect end)
end

-- A control's new look first, drawn fast, then its action, which may take a while (the
-- book is laid out again)
function Sheet:press(rect, action)
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.05, action)
end

function Sheet:cancel()
    local tab = self.tabs[self.current]
    if tab.cancel then tab:cancel() end
end

--- Lays the sheet out again after the screen changes size (rotating from the Rotate
--- sheet). The plugin calls this: the reader's SetDimensions doesn't reach widgets over it.
function Sheet:relayout()
    self:cancel()
    self:layout()
    self:redraw(self.dimen)
end

-- Gestures ------------------------------------------------------------------------------

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end
Sheet.hit = hit

function Sheet:choose(i)
    if i == self.current then return end
    self:cancel()
    self.current = i
    self:layout()
    self:redraw()
end

function Sheet:onTap(_, ges)
    local pos = ges.pos
    if not hit(self.rect, pos) then return self:onClose() end
    for i, tab in ipairs(self.tabs) do
        if hit(tab.button, pos) then
            self:choose(i)
            return true
        end
    end
    local tab = self.tabs[self.current]
    if hit(self.body, pos) and tab.onTap then tab:onTap(pos) end
    return true
end

local function forward(method)
    return function(self, _, ges)
        local tab = self.tabs[self.current]
        if tab[method] then tab[method](tab, ges) end
        return true
    end
end

Sheet.onPan = forward("onPan")
Sheet.onPanRelease = forward("onPanRelease")
Sheet.onSwipe = forward("onSwipe")
Sheet.onHoldPan = forward("onPan")
Sheet.onHoldRelease = forward("onPanRelease")

function Sheet:onHold() return true end

return Sheet
