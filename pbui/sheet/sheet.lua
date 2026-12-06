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
    tab:controlAt(pos)        -- optional: the control under pos, for the sheet to press
                              -- (Overlay.withTargets lists a tab's own targets for it)
    tab:onSwipe(ges), tab:onPan(ges), tab:onPanRelease(ges)  -- optional
    tab.sheet                 -- set to the sheet, for sheet:redraw() and sheet:press()
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Overlay = require("pbui/base/overlay")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local Sheet = Overlay:extend {
    press_delay = 0.05,
    name = "pbui_sheet",
    ui = nil,
    tabs = nil,
    -- The thick line under the chosen tab: dp(4) in Settings, dp(2) in Rotate
    underline = 4,
    -- Heights in dp (ReadingSettings.qml, RotateGSensor.qml): lower in landscape
    height = 277,
    landscape_height = 229,
    on_close = nil,
}

function Sheet:init()
    self.current = self.current or 1
    for _index, tab in ipairs(self.tabs) do
        tab.sheet = self
    end
    self:keys { Close = "Back" }
    self:layout()
end

function Sheet:layout()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }

    local icon = Theme.icon_size
    local top = h - dp(w > h and self.landscape_height or self.height)
    self.rect = Geom:new { x = 0, y = top, w = w, h = h - top }
    -- The tabs' row: icon high plus room for the line under the chosen one, which runs
    -- along the bottom of the tab's icon, over the line beneath the row
    local margin = dp(4)
    self.row = Geom:new { x = 0, y = top + Theme.line, w = w, h = icon + margin }
    local tab_y = self.row.y + math.floor(margin / 2)
    self.bottom_line_y = self.row.y + self.row.h - margin + margin % 2
    self.body = Geom:new {
        x = 0,
        y = self.bottom_line_y + Theme.line,
        w = w,
        h = h - self.bottom_line_y - Theme.line,
    }

    -- Each tab is its icon and an offset; the chosen one adds its name (dp(3) after the
    -- icon, which the firmware leaves out of the tab's width)
    local x = dp(20)
    local face = Theme.face("body", true)
    for i, tab in ipairs(self.tabs) do
        local tab_w = icon + dp(20)
        if i == self.current then
            tab.label_w = Draw.textWidth(tab.label, face)
            tab_w = tab_w + tab.label_w
        end
        tab.button = Geom:new { x = x, y = tab_y, w = tab_w, h = icon }
        x = x + tab_w
    end
    self.tabs[self.current]:layout(self.body)
    self:layoutTargets()
    self:listen { "tap", "hold", "pan", "pan_release", "swipe", "hold_pan", "hold_release" }
end

-- What a tap takes on the sheet itself: the tabs, which show no press, as the firmware's.
-- The chosen tab's controls come after them (controlAt), then what's left (onTapElse)
function Sheet:layoutTargets()
    self.targets = {}
    for i, tab in ipairs(self.tabs) do
        table.insert(self.targets, {
            rect = tab.button,
            plain = true,
            action = function()
                self:selectTab(i)
            end,
        })
    end
end

function Sheet:paintTabs(bb)
    local w = self.rect.w
    Draw.fill(bb, 0, self.rect.y, w, self.body.y - self.rect.y, Theme.WHITE)
    local icon = Theme.icon_size
    local face = Theme.face("body", true)
    for i, tab in ipairs(self.tabs) do
        local button = tab.button
        Draw.icon(bb, tab.icon, Geom:new { x = button.x, y = button.y, w = icon, h = icon })
        if i == self.current then
            Draw.text(
                bb,
                tab.label,
                face,
                Geom:new { x = button.x + icon + dp(3), y = button.y, w = tab.label_w, h = icon },
                "left"
            )
        end
    end
    -- The lines over the icons' white edges, then the chosen tab's line over them
    Draw.fill(bb, 0, self.rect.y, w, Theme.line, Theme.BLACK)
    Draw.fill(bb, 0, self.bottom_line_y, w, Theme.line, Theme.BLACK)
    local b = self.tabs[self.current].button
    local lh = dp(self.underline)
    lh = lh + lh % 2
    Draw.roundedRect(bb, b.x, b.y + b.h - lh, b.w, lh, Theme.BLACK, math.floor(lh / 2))
end

function Sheet:paintTo(bb, x, y)
    Draw.fill(bb, self.body.x, self.body.y, self.body.w, self.body.h, Theme.WHITE)
    self.tabs[self.current]:paintTo(bb)
    self:paintTabs(bb)
end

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
function Sheet:redrawArea()
    return self.rect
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

function Sheet:selectTab(i)
    if i == self.current then return end
    self:cancel()
    self.current = i
    self:layout()
    self:redraw()
end

--- The chosen tab's control under pos (Overlay.control), if any.
function Sheet:controlAt(pos)
    local tab = self.tabs[self.current]
    if not pos:intersectWith(self.body) or not tab.controlAt then return nil end
    return tab:controlAt(pos)
end

-- The tabs, then the chosen tab's controls, then what it takes without a press (a tab's own
-- plain targets), then the rest
function Sheet:onTap(_args, ges)
    local pos = ges.pos
    if pos:intersectWith(self.rect) and not self:tapTarget(pos) then
        local c = self:controlAt(pos)
        if c then return self:pressControl(c) end
        local tab = self.tabs[self.current]
        local t = pos:intersectWith(self.body) and tab.targetAt and tab:targetAt(pos)
        if t and t.plain then t.action(pos) end
    end
    return self:onTapElse(pos)
end

-- Anything else on the sheet does nothing; a tap above it closes it
function Sheet:onTapElse(pos)
    if not pos:intersectWith(self.rect) then return self:onClose() end
    return true
end

local function forward(method)
    return function(self, _args, ges)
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

function Sheet:onHold()
    return true
end

return Sheet
