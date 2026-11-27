--[[--
The system panel, as the firmware's control panel drops down from the status bar's handle:
the date and time with settings and ··· buttons, a row of round shortcut buttons, the
frontlight switch, brightness and SMARTlight (warmth) sliders, and a handle to close it.
Everything below it fades to half white.

Layout from the firmware's control_panel_mgr (Main.qml, PanelHeader.qml, ShortcutsView.qml,
FrontlightView.qml and the rest), portrait, checked against a capture from the Era Color.
Most of its sizes are design pixels (Theme.fromDesign).

Each slider has an Auto box, as the firmware's has, which greys the slider while it's on.
On a PocketBook they're the firmware's own Auto settings; elsewhere only warmth has one,
KOReader's auto warmth plugin (light.lua).

On a PocketBook the status bar's handle opens the firmware's own panel instead
(systempanel.lua), whose changes persist; this copy is what opens elsewhere.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen

local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Light = require("pbui/light")
local Settings = require("pbui/settings")
local Shortcuts = require("pbui/shortcuts")
local Slider = require("pbui/slider")
local Theme = require("pbui/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

-- The shortest time between changes to the light while a slider is dragged (seconds)
local DRAG_INTERVAL = 0.05

local Panel = InputContainer:extend{
    name = "pbui_panel",
    ui = nil,
    -- Called after the panel closes itself and the menu should go too
    close_menu = nil,
    on_unavailable = nil,
}

function Panel:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    self.covers_fullscreen = false
    local range = self.dimen
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = range } },
        Pan = { GestureRange:new{ ges = "pan", range = range } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = range } },
        Swipe = { GestureRange:new{ ges = "swipe", range = range } },
        Hold = { GestureRange:new{ ges = "hold", range = range } },
        HoldPan = { GestureRange:new{ ges = "hold_pan", range = range } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = range } },
    }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.powerd = Device:getPowerDevice()
    self.shortcuts = Shortcuts.forReader(self.ui)
    self:layout(w)
    self.applyDragLater = function()
        self.drag_scheduled = false
        if self.dragging then self:applyDrag() end
    end
    self.redrawLater = function() self:redraw() end
end

function Panel:layout(w)
    local y

    -- Header: the date, then settings and ···, over a line
    local header_h = Theme.status_bar_height_panel
    local icon = Theme.icon_size
    local margin = fd(20)
    local more = Geom:new{ x = w - margin - icon, y = math.floor((header_h - icon) / 2 + 0.5), w = icon, h = icon }
    local settings = Geom:new{ x = more.x - fd(12) - icon, y = more.y, w = icon, h = icon }
    self.header = {
        rect = Geom:new{ x = 0, y = 0, w = w, h = header_h },
        date = Geom:new{ x = margin + fd(6), y = 0, w = settings.x - fd(12) - margin - fd(6), h = header_h - 1 },
        settings = settings,
        more = more,
    }
    y = header_h

    -- The shortcuts, side by side, over a dotted line
    local row_h = fd(234)
    local side = fd(18)
    local spacing = fd(12)
    local n = #self.shortcuts
    local cell_w = n > 0 and math.floor((w - 2 * side - spacing * (n - 1)) / n + 0.5) or 0
    self.shortcut_cells = {}
    for i, s in ipairs(self.shortcuts) do
        local cell = Geom:new{ x = side + (i - 1) * (cell_w + spacing), y = y, w = cell_w, h = row_h }
        local icon_rect = Geom:new{ x = cell.x + math.floor((cell_w - icon) / 2), y = y + fd(40), w = icon, h = icon }
        -- Qt puts top-aligned text a little higher in its box than TextWidget does
        local label = Geom:new{ x = cell.x, y = icon_rect.y + icon + fd(20) - dp(2.3), w = cell_w, h = Theme.line_height("body_small") }
        table.insert(self.shortcut_cells, { shortcut = s, cell = cell, icon = icon_rect, label = label })
    end
    self.shortcuts_line_y = y + row_h - 1
    y = y + row_h

    -- Frontlight on and off, over a dotted line
    local switch_h = fd(103)
    self.has_frontlight = Device:hasFrontlight()
    if self.has_frontlight then
        local switch_icon = Icons.widget("switch_on")
        local switch = switch_icon and switch_icon:getSize() or { w = dp(66.7), h = dp(28) }
        self.frontlight = {
            rect = Geom:new{ x = 0, y = y, w = w, h = switch_h },
            label = Geom:new{ x = fd(76), y = y, w = w / 2, h = switch_h - 1 },
            switch = Geom:new{ x = w - fd(63) - switch.w, y = y + math.floor((switch_h - 1 - switch.h) / 2), w = switch.w, h = switch.h },
            line_y = y + switch_h - 1,
        }
        y = y + switch_h

        -- Brightness, then SMARTlight: a label, then minus, a slider and plus
        self.controls = {}
        local function control(id, top_margin, title, icons, pointer)
            y = y + top_margin
            local label = Geom:new{ x = fd(76), y = y, w = w - fd(76) - fd(71), h = fd(64) }
            local row_y = y + fd(64)
            -- Qt's layout puts this row a pixel lower than its sizes add up to
            local items_y = row_y + 1
            local left, right = fd(70), w - fd(68)
            local minus = Geom:new{ x = left, y = items_y, w = icon, h = icon }
            local plus = Geom:new{ x = right - icon, y = items_y, w = icon, h = icon }
            local slider = Slider:new{
                pointer = pointer, pointer_disabled = pointer .. "_gray",
                dot = fd(10), thin = math.floor(dp(1.6) + 0.5), rect = Geom:new{},
            }
            local ph = slider.pointer_size.h
            slider.rect = Geom:new{
                x = minus.x + icon + fd(10), y = items_y + math.floor((icon - ph) / 2),
                w = plus.x - fd(10) - (minus.x + icon + fd(10)), h = ph,
            }
            local c = {
                id = id, title = title, label = label, minus = minus, plus = plus, slider = slider,
                icons = icons, rect = Geom:new{ x = 0, y = y, w = w, h = fd(64) + icon },
            }
            -- Its Auto box at the label row's right, then "Auto"
            if Light.hasAuto(id, self.ui) then
                local box_icon = Icons.widget("marginless_checkbox_square_off")
                local box = box_icon and box_icon:getSize() or { w = icon, h = icon }
                local text_w = Draw.textWidth(_("Auto"), Theme.face("body_small"))
                -- Qt's measure of "Auto" ends a pixel further right, and its box sits a pixel nearer
                local text = Geom:new{ x = label.x + label.w - text_w + 1, y = y, w = text_w, h = label.h }
                local box_rect = Geom:new{ x = text.x - fd(15) - box.w + 1, y = y + math.floor((label.h - box.h) / 2), w = box.w, h = box.h }
                label.w = box_rect.x - label.x
                c.auto = {
                    box = box_rect, text = text,
                    -- Box and word, a little taller than the row, to tap
                    hit = Geom:new{ x = box_rect.x - fd(10), y = y, w = text.x + text.w - box_rect.x + fd(20), h = label.h },
                }
            end
            table.insert(self.controls, c)
            y = row_y + icon
        end
        control("brightness", fd(20), _("Brightness"), "frontlight", "ctrl_panel_fl_regulator_dual")
        if Device:hasNaturalLight() then
            control("warmth", fd(5), _("SMARTlight"), "smartlight", "ctrl_panel_fl_regulator_dual")
        end
    end

    -- Footer: a dotted line, the handle to close the panel, and a line under it
    local footer_h = Theme.status_bar_height_panel
    self.footer = { rect = Geom:new{ x = 0, y = y, w = w, h = footer_h } }
    y = y + footer_h
    self.rect = Geom:new{ x = 0, y = 0, w = w, h = y }
end

-- The frontlight's values, as fractions of their ranges -----------------------------------

function Panel:lightOn()
    return self.powerd:isFrontlightOn()
end

function Panel:range(id)
    local p = self.powerd
    if id == "warmth" then return p.fl_warmth_min, p.fl_warmth_max end
    return p.fl_min, p.fl_max
end

function Panel:value(id)
    if id == "warmth" then return self.powerd:frontlightWarmth() end
    -- KOReader says 0 while the light's off; the firmware keeps showing the level, greyed
    if not self:lightOn() then return self.powerd.fl_intensity or self.powerd.fl_min end
    return self.powerd:frontlightIntensity()
end

function Panel:setValue(id, v)
    local lo, hi = self:range(id)
    -- KOReader's lowest brightness turns the light off, and then won't turn it back on
    -- (BasePowerD:turnOnFrontlight). The firmware's slider only dims; its switch turns the
    -- light off. So the slider stops a step above.
    if id == "brightness" then lo = lo + 1 end
    v = math.max(lo, math.min(hi, math.floor(v + 0.5)))
    if id == "warmth" then
        self.powerd:setWarmth(v)
    else
        self.powerd:setIntensity(v)
    end
end

function Panel:fraction(id)
    local lo, hi = self:range(id)
    if hi <= lo then return 0 end
    return (self:value(id) - lo) / (hi - lo)
end

-- A slider can only change while the light is on, as the firmware has it, and its Auto is off
function Panel:controlEnabled(c)
    return self:lightOn() and not (c.auto and Light.isAuto(c.id, self.ui))
end

function Panel:toggleAuto(c)
    Light.setAuto(c.id, not Light.isAuto(c.id, self.ui), self.ui)
    self:redraw(c.rect)
    -- Turned on, the firmware sets the light to its own level soon after
    if Light.isSystem() then
        UIManager:unschedule(self.redrawLater)
        UIManager:scheduleIn(0.5, self.redrawLater)
        UIManager:scheduleIn(1.5, self.redrawLater)
    end
end

-- Painting ------------------------------------------------------------------------------

local function dateText()
    -- "WEDNESDAY NOVEMBER 25, 12:20", as the firmware's header shows it
    return (os.date("%A %B ") .. tonumber(os.date("%d")) .. os.date(", %H:%M")):upper()
end

function Panel:paintHeader(bb)
    local hd = self.header
    Draw.text(bb, dateText(), Theme.face("body"), hd.date, "left")
    Draw.icon(bb, self.pressed == "settings" and "desktop_app_settings_f" or "desktop_app_settings", hd.settings)
    Draw.icon(bb, self.pressed == "more" and "more_inv" or "more", hd.more)
    Draw.fill(bb, 0, hd.rect.h - 1, hd.rect.w, Theme.line, Theme.BLACK)
end

function Panel:paintShortcuts(bb)
    for _i, c in ipairs(self.shortcut_cells) do
        local s = c.shortcut
        local on = s.state and s.state(self.ui)
        Draw.icon(bb, on and s.icon_on or s.icon, c.icon)
        Draw.text(bb, s.title, Theme.face("body_small"), c.label)
    end
    local side = fd(48)
    Draw.dottedLine(bb, side, self.shortcuts_line_y, self.dimen.w - 2 * side, Theme.BLACK)
end

function Panel:paintFrontlight(bb)
    local f = self.frontlight
    local on = self:lightOn()
    Draw.text(bb, _("Frontlight"):upper(), Theme.face("body"), f.label, "left")
    Draw.icon(bb, on and "switch_on" or "switch_off", f.switch)
    local side = fd(48)
    Draw.dottedLine(bb, side, f.line_y, self.dimen.w - 2 * side, Theme.BLACK)

    for _i, c in ipairs(self.controls) do
        local enabled = self:controlEnabled(c)
        Draw.text(bb, c.title, Theme.face("body_small"), c.label, "left")
        if c.auto then
            local auto = Light.isAuto(c.id, self.ui)
            Draw.icon(bb, auto and "marginless_checkbox_square_on" or "marginless_checkbox_square_off", c.auto.box)
            Draw.text(bb, _("Auto"), Theme.face("body_small"), c.auto.text, "left")
        end
        local suffix = enabled and "" or "_disabled"
        Draw.icon(bb, c.icons .. "_minus" .. (self.pressed == c.id .. "_minus" and "_inv" or suffix), c.minus)
        Draw.icon(bb, c.icons .. "_plus" .. (self.pressed == c.id .. "_plus" and "_inv" or suffix), c.plus)
        c.slider.enabled = enabled
        local x = self.dragging == c and self.drag_x or nil
        c.slider:paintTo(bb, self:fraction(c.id), x)
    end
end

function Panel:paintFooter(bb)
    local r = self.footer.rect
    Draw.dottedLine(bb, 0, r.y, r.w, Theme.BLACK)
    Draw.icon(bb, self.pressed == "close" and "ctrl_panel_wrapper_f" or "ctrl_panel_wrapper",
        Geom:new{ x = 0, y = r.y + 1, w = r.w, h = r.h - 1 })
    Draw.fill(bb, 0, r.y + r.h - 1, r.w, Theme.line, Theme.BLACK)
end

-- What's beneath fades, as the firmware lays half-transparent white (#80FFFFFF) over it.
-- It's faded once, from the screen as the panel first draws over it, and kept: the panel
-- is often redrawn alone, over what's already faded, and sometimes with everything beneath
-- it. Night mode inverts the screen, so it's faded afresh then.
function Panel:paintFade(bb)
    local y, w, h = self.rect.h, self.dimen.w, self.dimen.h - self.rect.h
    if h <= 0 then return end
    if not self.fade then
        Draw.lighten(bb, 0, y, w, h, 0x80 / 0xFF)
        self.fade = Draw.buffer(w, h, bb)
        Draw.copyRaw(self.fade, bb, 0, 0, 0, y, w, h)
    else
        Draw.copyRaw(bb, self.fade, 0, y, 0, 0, w, h)
    end
end

function Panel:freeFade()
    if self.fade then
        self.fade:free()
        self.fade = nil
    end
end

function Panel:onToggleNightMode() self:freeFade() end
function Panel:onSetNightMode() self:freeFade() end

function Panel:paintTo(bb, x, y)
    self:paintFade(bb)
    Draw.fill(bb, 0, 0, self.rect.w, self.rect.h, Theme.WHITE)
    self:paintHeader(bb)
    self:paintShortcuts(bb)
    if self.has_frontlight then self:paintFrontlight(bb) end
    self:paintFooter(bb)
end

-- Showing and closing -------------------------------------------------------------------

function Panel:show()
    UIManager:show(self)
    UIManager:setDirty(nil, "ui", self.dimen)
end

function Panel:onClose()
    self:stopDrag()
    UIManager:unschedule(self.redrawLater)
    UIManager:close(self)
    self:freeFade()
    UIManager:setDirty(nil, "ui", self.dimen)
    return true
end

--- Closes the panel and the menu beneath, for actions that go elsewhere.
function Panel:closeAll()
    self:onClose()
    if self.close_menu then self.close_menu() end
end

function Panel:redraw(rect, mode)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.rect end)
end

-- KOReader tells every widget when these change, from here or elsewhere
function Panel:onNetworkConnected() self:redraw() end
function Panel:onNetworkDisconnected() self:redraw() end
function Panel:onFrontlightStateChanged() self:redraw() end

-- Gestures ------------------------------------------------------------------------------

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end

-- A button's pressed look first, drawn fast, then its action
function Panel:press(id, rect, action)
    self.pressed = id
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        self.pressed = nil
        action()
    end)
end

function Panel:controlAt(pos)
    for _i, c in ipairs(self.controls or {}) do
        local r = c.slider.rect
        if pos.x >= r.x - dp(10) and pos.x < r.x + r.w + dp(10) and pos.y >= c.minus.y and pos.y < c.minus.y + c.minus.h then
            return c
        end
    end
end

function Panel:onTap(_, ges)
    local pos = ges.pos
    if not hit(self.rect, pos) then
        -- Tapping what's faded closes the panel, back to the menu
        return self:onClose()
    end
    local hd = self.header
    if hit(hd.settings, pos) then
        self:press("settings", hd.settings, function() self:act("settings") end)
        return true
    end
    if hit(hd.more, pos) then
        self:press("more", hd.more, function() self:act("more") end)
        return true
    end
    for _i, c in ipairs(self.shortcut_cells) do
        if hit(c.cell, pos) then
            c.shortcut.run(self.ui, self)
            -- Its state may change at once (night mode) or later (Wi-Fi, which redraws
            -- when KOReader says it's connected)
            if c.shortcut.state then UIManager:nextTick(function() self:redraw() end) end
            return true
        end
    end
    if self.has_frontlight then
        local f = self.frontlight
        if hit(f.rect, pos) then
            self:toggleLight()
            UIManager:nextTick(function() self:redraw() end)
            return true
        end
        for _i, c in ipairs(self.controls) do
            if c.auto and hit(c.auto.hit, pos) then
                self:toggleAuto(c)
                return true
            end
        end
        for _i, c in ipairs(self.controls) do
            if self:controlEnabled(c) then
                local lo, hi = self:range(c.id)
                local step = math.max(1, (hi - lo) / 100)
                if hit(c.minus, pos) then
                    self:press(c.id .. "_minus", c.minus, function()
                        self:setValue(c.id, self:value(c.id) - step)
                        self:redraw(c.rect)
                    end)
                    return true
                end
                if hit(c.plus, pos) then
                    self:press(c.id .. "_plus", c.plus, function()
                        self:setValue(c.id, self:value(c.id) + step)
                        self:redraw(c.rect)
                    end)
                    return true
                end
            end
        end
        local c = self:controlAt(pos)
        if c and self:controlEnabled(c) then
            self:setFraction(c, c.slider:fractionAt(pos.x))
            self:redraw(c.rect)
            return true
        end
    end
    if hit(self.footer.rect, pos) then
        self:press("close", self.footer.rect, function() self:onClose() end)
        return true
    end
    return true
end

-- KOReader won't turn the light on at its lowest brightness (left there by its own
-- settings, say), so turn it on at the step above
function Panel:toggleLight()
    local p = self.powerd
    if not self:lightOn() and (p.fl_intensity or p.fl_min) <= p.fl_min then
        p:setIntensity(p.fl_min + 1)
    else
        UIManager:broadcastEvent(Event:new("ToggleFrontlight"))
    end
end

function Panel:setFraction(c, f)
    local lo, hi = self:range(c.id)
    self:setValue(c.id, lo + f * (hi - lo))
end

-- Dragging a slider changes the light as it goes, at most every DRAG_INTERVAL
function Panel:onPan(_, ges)
    if not self.dragging then
        local c = self:controlAt(ges.pos)
        if not (c and self:controlEnabled(c)) then return true end
        self.dragging = c
    end
    local x0, x1 = self.dragging.slider:ends()
    self.drag_x = math.max(x0, math.min(x1, math.floor(ges.pos.x + 0.5)))
    if not self.drag_scheduled then
        self.drag_scheduled = true
        UIManager:scheduleIn(DRAG_INTERVAL, self.applyDragLater)
    end
    return true
end
Panel.onHoldPan = Panel.onPan

function Panel:applyDrag()
    local c = self.dragging
    self:setFraction(c, c.slider:fractionAt(self.drag_x))
    self:redraw(c.rect, "a2")
end

function Panel:stopDrag()
    if self.drag_scheduled then
        UIManager:unschedule(self.applyDragLater)
        self.drag_scheduled = false
    end
    self.dragging, self.drag_x = nil, nil
end

function Panel:endDrag(x)
    local c = self.dragging
    if not c then return true end
    self:stopDrag()
    self:setFraction(c, c.slider:fractionAt(x))
    self:redraw(c.rect)
    return true
end

function Panel:onPanRelease(_, ges) return self:endDrag(ges.pos.x) end
function Panel:onHoldRelease(_, ges) return self:endDrag(ges.pos.x) end

function Panel:onSwipe(_, ges)
    if self.dragging then return self:endDrag((ges.end_pos or ges.pos).x) end
    local c = self:controlAt(ges.pos)
    if c and self:controlEnabled(c) then
        self.dragging = c
        return self:endDrag((ges.end_pos or ges.pos).x)
    end
    -- Swiping up anywhere closes it, as the firmware's panel does
    if ges.direction == "north" then return self:onClose() end
    return true
end

function Panel:onHold() return true end

-- Actions -------------------------------------------------------------------------------

function Panel:act(id)
    if id == "settings" then
        -- KOReader's settings, in place of the firmware's Settings app
        self:closeAll()
        Settings:new{ ui = self.ui }:show()
        return
    end
    if self.on_unavailable then self.on_unavailable(id) end
    self:redraw()
end

return Panel
