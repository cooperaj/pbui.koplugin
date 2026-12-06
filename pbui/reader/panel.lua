--[[--
The system panel, as the firmware's control panel drops down from the status bar's handle:
the date and time with settings and ··· buttons, a row of round shortcut buttons, the
frontlight switch, brightness and SMARTlight (warmth) sliders, and a handle to close it.
Everything below it fades to half white.

Layout from the firmware's control_panel_mgr (Main.qml, PanelHeader.qml, ShortcutsView.qml,
FrontlightView.qml and the rest), portrait, checked against a capture of the firmware's.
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
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Fade = require("pbui/base/fade")
local Icons = require("pbui/base/icons")
local Light = require("pbui/device/light")
local Overlay = require("pbui/base/overlay")
local SettingsScreen = require("pbui/reader/settingsscreen")
local Slider = require("pbui/widgets/slider")
local Sync = require("pbui/device/sync")
local Theme = require("pbui/base/theme")
local Throttle = require("pbui/base/throttle")

local dp = Theme.dp
local fd = Theme.fromDesign

-- The shortest time between changes to the light while a slider is dragged (seconds)

-- The round buttons, as KOReader actions: id, title, icon, icon_on (the firmware's "_f" icon,
-- white on a black circle, for when it's on), and functions of the reader taking the ReaderUI:
-- available(ui), state(ui) (on or off; nil for actions without one) and run(ui, panel). The
-- firmware's panel shows five, chosen under ··· > Customize controls, with Wi-Fi, Bluetooth,
-- DARKmode, Flight Mode and Sync to start with. KOReader has no Bluetooth or flight mode, so
-- the defaults here swap those for G-Sensor and Search, both choices the firmware offers too.
-- Sync runs every sync KOReader's plugins offer (sync.lua).
local SHORTCUTS = {
    {
        id = "wifi",
        title = _("Wi-Fi"),
        icon = "ctrl_panel_wifi",
        icon_on = "ctrl_panel_wifi_f",
        available = function()
            return Device:hasWifiToggle()
        end,
        state = function()
            return NetworkMgr:isWifiOn()
        end,
        run = function()
            UIManager:broadcastEvent(Event:new("ToggleWifi"))
        end,
    },
    {
        id = "night_mode",
        title = _("DARKmode"),
        icon = "ctrl_panel_night_mode",
        icon_on = "ctrl_panel_night_mode_f",
        available = function()
            return true
        end,
        state = function()
            return G_reader_settings:isTrue("night_mode")
        end,
        run = function()
            UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        end,
    },
    {
        id = "gsensor",
        title = _("G-Sensor"),
        icon = "ctrl_panel_auto_rotate",
        icon_on = "ctrl_panel_auto_rotate_f",
        available = function()
            return Device:hasGSensor()
        end,
        state = function()
            return not G_reader_settings:isTrue("input_ignore_gsensor")
        end,
        run = function()
            UIManager:broadcastEvent(Event:new("ToggleGSensor"))
        end,
    },
    {
        id = "search",
        title = _("Search"),
        icon = "ctrl_panel_search",
        icon_on = "ctrl_panel_search_f",
        available = function(ui)
            return ui.search ~= nil
        end,
        run = function(ui, panel)
            panel:closeAll()
            ui:handleEvent(Event:new("ShowFulltextSearchInput"))
        end,
    },
    {
        id = "sync",
        title = _("Sync"),
        icon = "ctrl_panel_sync",
        icon_on = "ctrl_panel_sync_f",
        -- Every sync KOReader's plugins offer (see sync.lua)
        available = function(ui)
            return Sync.canSync(ui)
        end,
        run = function(ui, panel)
            panel:closeAll()
            Sync.syncAll(ui)
        end,
    },
}

-- The shortcuts to show, in order: the defaults this device and reader can use
local function shortcutsFor(ui)
    local list = {}
    for _i, s in ipairs(SHORTCUTS) do
        if s.available(ui) then table.insert(list, s) end
    end
    return list
end

local Panel = Overlay:extend {
    name = "pbui_panel",
    ui = nil,
    -- Called after the panel closes itself and the menu should go too
    close_menu = nil,
    on_unavailable = nil,
}

function Panel:init()
    self.fader = Fade.new(0x80 / 0xFF)
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }
    self:keys { Close = "Back" }
    self.powerd = Device:getPowerDevice()
    self.shortcuts = shortcutsFor(self.ui)
    self:layout(w)
    self:listen { "tap", "pan", "pan_release", "swipe", "hold", "hold_pan", "hold_release" }
    self.drag_throttle = Throttle.new(function()
        if self.dragging then self:applyDrag() end
    end)
    self.redrawLater = function()
        self:redraw()
    end
end

function Panel:layout(w)
    local y

    -- Header: the date, then settings and ···, over a line
    local header_h = Theme.status_bar_height_panel
    local icon = Theme.icon_size
    local margin = fd(20)
    local more = Geom:new {
        x = w - margin - icon,
        y = math.floor((header_h - icon) / 2 + 0.5),
        w = icon,
        h = icon,
    }
    local settings = Geom:new { x = more.x - fd(12) - icon, y = more.y, w = icon, h = icon }
    self.header = {
        rect = Geom:new { x = 0, y = 0, w = w, h = header_h },
        date = Geom:new {
            x = margin + fd(6),
            y = 0,
            w = settings.x - fd(12) - margin - fd(6),
            h = header_h - 1,
        },
        settings = settings,
        more = more,
    }
    y = header_h

    -- The shortcuts, side by side, over a dotted line
    local row_h = fd(234)
    local side = fd(18)
    local spacing = fd(12)
    local shortcut_count = #self.shortcuts
    local cell_w = shortcut_count > 0
            and math.floor((w - 2 * side - spacing * (shortcut_count - 1)) / shortcut_count + 0.5)
        or 0
    self.shortcut_cells = {}
    for i, shortcut in ipairs(self.shortcuts) do
        local cell =
            Geom:new { x = side + (i - 1) * (cell_w + spacing), y = y, w = cell_w, h = row_h }
        local icon_rect = Geom:new {
            x = cell.x + math.floor((cell_w - icon) / 2),
            y = y + fd(40),
            w = icon,
            h = icon,
        }
        -- Qt puts top-aligned text a little higher in its box than TextWidget does
        local label = Geom:new {
            x = cell.x,
            y = icon_rect.y + icon + fd(20) - dp(2.3),
            w = cell_w,
            h = Theme.lineHeight("body_small"),
        }
        table.insert(
            self.shortcut_cells,
            { shortcut = shortcut, cell = cell, icon = icon_rect, label = label }
        )
    end
    self.shortcuts_line_y = y + row_h - 1
    y = y + row_h

    -- Frontlight on and off, over a dotted line
    local switch_h = fd(103)
    self.has_frontlight = Device:hasFrontlight()
    if self.has_frontlight then
        local switch = Icons.size("switch_on", dp(66.7), dp(28))
        self.frontlight = {
            rect = Geom:new { x = 0, y = y, w = w, h = switch_h },
            label = Geom:new { x = fd(76), y = y, w = w / 2, h = switch_h - 1 },
            switch = Geom:new {
                x = w - fd(63) - switch.w,
                y = y + math.floor((switch_h - 1 - switch.h) / 2),
                w = switch.w,
                h = switch.h,
            },
            line_y = y + switch_h - 1,
        }
        y = y + switch_h

        -- Brightness, then SMARTlight: a label, then minus, a slider and plus
        self.controls = {}
        y = self:layoutControl(
            y,
            w,
            icon,
            "brightness",
            fd(20),
            _("Brightness"),
            "frontlight",
            "ctrl_panel_fl_regulator_dual"
        )
        if Device:hasNaturalLight() then
            y = self:layoutControl(
                y,
                w,
                icon,
                "warmth",
                fd(5),
                _("SMARTlight"),
                "smartlight",
                "ctrl_panel_fl_regulator_dual"
            )
        end
    end

    -- Footer: a dotted line, the handle to close the panel, and a line under it
    local footer_h = Theme.status_bar_height_panel
    self.footer = { rect = Geom:new { x = 0, y = y, w = w, h = footer_h } }
    y = y + footer_h
    self.rect = Geom:new { x = 0, y = 0, w = w, h = y }
    self:layoutTargets()
end

-- What a tap takes, in the order they're tried
function Panel:layoutTargets()
    local header = self.header
    local function press(id, rect)
        return {
            id = id,
            rect = rect,
            action = function()
                self:runAction(id)
            end,
        }
    end
    self.targets = { press("settings", header.settings), press("more", header.more) }
    local function add(t)
        table.insert(self.targets, t)
    end

    for _i, shortcut in ipairs(self.shortcut_cells) do
        add {
            rect = shortcut.cell,
            plain = true,
            action = function()
                shortcut.shortcut.run(self.ui, self)
                -- Its state may change at once (night mode) or later (Wi-Fi, which redraws
                -- when KOReader says it's connected)
                if shortcut.shortcut.state then
                    UIManager:nextTick(function()
                        self:redraw()
                    end)
                end
            end,
        }
    end

    if self.has_frontlight then
        add {
            rect = self.frontlight.rect,
            plain = true,
            action = function()
                self:toggleLight()
                UIManager:nextTick(function()
                    self:redraw()
                end)
            end,
        }
        for _i, control in ipairs(self.controls) do
            if control.auto then
                add {
                    rect = control.auto.hit,
                    plain = true,
                    action = function()
                        self:toggleAuto(control)
                    end,
                }
            end
        end
        -- − and + a step down and up, while the control works
        local function enabled(c)
            return function()
                return self:controlEnabled(c)
            end
        end
        for _i, control in ipairs(self.controls) do
            local buttons = { { control.minus, "_minus", -1 }, { control.plus, "_plus", 1 } }
            for _j, button in ipairs(buttons) do
                add {
                    id = control.id .. button[2],
                    rect = button[1],
                    enabled = enabled(control),
                    action = function()
                        local lo, hi = self:range(control.id)
                        local step = math.max(1, (hi - lo) / 100)
                        self:setValue(control.id, self:value(control.id) + button[3] * step)
                        self:redraw(control.rect)
                    end,
                }
            end
        end
        for _i, control in ipairs(self.controls) do
            add {
                rect = control.slider_hit,
                plain = true,
                enabled = enabled(control),
                action = function(pos)
                    self:setFraction(control, control.slider:fractionAt(pos.x))
                    self:redraw(control.rect)
                end,
            }
        end
    end

    add {
        id = "close",
        rect = self.footer.rect,
        action = function()
            self:onClose()
        end,
    }
end

-- A light control laid out from y on a panel w wide, its icons icon square: a label (and
-- its Auto box, where there's one), then −, a slider and +. Returns the y after it.
function Panel:layoutControl(y, w, icon, id, top_margin, title, icons, pointer)
    y = y + top_margin
    local label = Geom:new { x = fd(76), y = y, w = w - fd(76) - fd(71), h = fd(64) }
    local row_y = y + fd(64)
    -- Qt's layout puts this row a pixel lower than its sizes add up to
    local items_y = row_y + 1
    local left, right = fd(70), w - fd(68)
    local minus = Geom:new { x = left, y = items_y, w = icon, h = icon }
    local plus = Geom:new { x = right - icon, y = items_y, w = icon, h = icon }
    local slider = Slider:new {
        pointer = pointer,
        pointer_disabled = pointer .. "_gray",
        dot = fd(10),
        thin = math.floor(dp(1.6) + 0.5),
        rect = Geom:new {},
    }
    local pointer_h = slider.pointer_size.h
    slider.rect = Geom:new {
        x = minus.x + icon + fd(10),
        y = items_y + math.floor((icon - pointer_h) / 2),
        w = plus.x - fd(10) - (minus.x + icon + fd(10)),
        h = pointer_h,
    }
    local control = {
        id = id,
        title = title,
        label = label,
        minus = minus,
        plus = plus,
        slider = slider,
        icons = icons,
        rect = Geom:new { x = 0, y = y, w = w, h = fd(64) + icon },
        -- The slider is easier to hit than its bar: dp(10) either side, and the buttons' height
        -- (Geom:intersectWith leaves a point's own pixel at the left and top edges out, so the
        -- rect starts a pixel before the first pixel it takes)
        slider_hit = Geom:new {
            x = slider.rect.x - dp(10) - 1,
            y = minus.y - 1,
            w = slider.rect.w + 2 * dp(10) + 1,
            h = minus.h + 1,
        },
    }
    -- Its Auto box at the label row's right, then "Auto"
    if Light.hasAuto(id, self.ui) then
        local box = Icons.size("marginless_checkbox_square_off", icon)
        local text_w = Draw.textWidth(_("Auto"), Theme.face("body_small"))
        -- Qt's measure of "Auto" ends a pixel further right, and its box sits a pixel nearer
        local text = Geom:new { x = label.x + label.w - text_w + 1, y = y, w = text_w, h = label.h }
        local box_rect = Geom:new {
            x = text.x - fd(15) - box.w + 1,
            y = y + math.floor((label.h - box.h) / 2),
            w = box.w,
            h = box.h,
        }
        label.w = box_rect.x - label.x
        control.auto = {
            box = box_rect,
            text = text,
            -- Box and word, a little taller than the row, to tap
            hit = Geom:new {
                x = box_rect.x - fd(10),
                y = y,
                w = text.x + text.w - box_rect.x + fd(20),
                h = label.h,
            },
        }
    end
    table.insert(self.controls, control)
    return row_y + icon
end

-- The frontlight's values, as fractions of their ranges -----------------------------------

function Panel:lightOn()
    return self.powerd:isFrontlightOn()
end

function Panel:range(id)
    local powerd = self.powerd
    if id == "warmth" then return powerd.fl_warmth_min, powerd.fl_warmth_max end
    return powerd.fl_min, powerd.fl_max
end

function Panel:value(id)
    if id == "warmth" then return self.powerd:frontlightWarmth() end
    -- KOReader says 0 while the light's off; the firmware keeps showing the level, greyed
    if not self:lightOn() then return self.powerd.fl_intensity or self.powerd.fl_min end
    return self.powerd:frontlightIntensity()
end

function Panel:setValue(id, value)
    local lo, hi = self:range(id)
    -- KOReader's lowest brightness turns the light off, and then won't turn it back on
    -- (BasePowerD:turnOnFrontlight). The firmware's slider only dims; its switch turns the
    -- light off. So the slider stops a step above.
    if id == "brightness" then lo = lo + 1 end
    value = math.max(lo, math.min(hi, math.floor(value + 0.5)))
    if id == "warmth" then
        self.powerd:setWarmth(value)
    else
        self.powerd:setIntensity(value)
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

function Panel:toggleAuto(control)
    Light.setAuto(control.id, not Light.isAuto(control.id, self.ui), self.ui)
    self:redraw(control.rect)
    -- Turned on, the firmware sets the light to its own level soon after
    if Light.isSystem() then
        UIManager:unschedule(self.redrawLater)
        UIManager:scheduleIn(0.5, self.redrawLater)
        UIManager:scheduleIn(1.5, self.redrawLater)
    end
end

function Panel:paintHeader(bb)
    local header = self.header
    -- "WEDNESDAY NOVEMBER 25, 12:20", as the firmware's header shows it
    local date = (os.date("%A %B ") .. tonumber(os.date("%d")) .. os.date(", %H:%M")):upper()
    Draw.text(bb, date, Theme.face("body"), header.date, "left")
    Draw.icon(
        bb,
        self.pressed == "settings" and "desktop_app_settings_f" or "desktop_app_settings",
        header.settings
    )
    Draw.icon(bb, self.pressed == "more" and "more_inv" or "more", header.more)
    Draw.fill(bb, 0, header.rect.h - 1, header.rect.w, Theme.line, Theme.BLACK)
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
    local frontlight = self.frontlight
    local light_on = self:lightOn()
    Draw.text(bb, _("Frontlight"):upper(), Theme.face("body"), frontlight.label, "left")
    Draw.icon(bb, light_on and "switch_on" or "switch_off", frontlight.switch)
    local side = fd(48)
    Draw.dottedLine(bb, side, frontlight.line_y, self.dimen.w - 2 * side, Theme.BLACK)

    for _i, control in ipairs(self.controls) do
        local enabled = self:controlEnabled(control)
        Draw.text(bb, control.title, Theme.face("body_small"), control.label, "left")
        if control.auto then
            local auto = Light.isAuto(control.id, self.ui)
            Draw.icon(
                bb,
                auto and "marginless_checkbox_square_on" or "marginless_checkbox_square_off",
                control.auto.box
            )
            Draw.text(bb, _("Auto"), Theme.face("body_small"), control.auto.text, "left")
        end
        local suffix = enabled and "" or "_disabled"
        Draw.icon(
            bb,
            control.icons
                .. "_minus"
                .. (self.pressed == control.id .. "_minus" and "_inv" or suffix),
            control.minus
        )
        local plus_id = control.id .. "_plus"
        Draw.icon(
            bb,
            control.icons .. "_plus" .. (self.pressed == plus_id and "_inv" or suffix),
            control.plus
        )
        control.slider.enabled = enabled
        local x = self.dragging == control and self.drag_x or nil
        control.slider:paintTo(bb, self:fraction(control.id), x)
    end
end

function Panel:paintFooter(bb)
    local footer_rect = self.footer.rect
    Draw.dottedLine(bb, 0, footer_rect.y, footer_rect.w, Theme.BLACK)
    Draw.icon(
        bb,
        self.pressed == "close" and "ctrl_panel_wrapper_f" or "ctrl_panel_wrapper",
        Geom:new { x = 0, y = footer_rect.y + 1, w = footer_rect.w, h = footer_rect.h - 1 }
    )
    Draw.fill(bb, 0, footer_rect.y + footer_rect.h - 1, footer_rect.w, Theme.line, Theme.BLACK)
end

-- What's beneath fades, as the firmware lays half-transparent white (#80FFFFFF) over it.
-- It's faded once, from the screen as the panel first draws over it, and kept: the panel
-- is often redrawn alone, over what's already faded, and sometimes with everything beneath
-- it. Night mode inverts the screen, so it's faded afresh then.
-- Below the panel, faded
function Panel:paintFade(bb)
    local y, w, h = self.rect.h, self.dimen.w, self.dimen.h - self.rect.h
    if h <= 0 then return end
    self.fader:paint(bb, Geom:new { x = 0, y = y, w = w, h = h })
end

function Panel:paintTo(bb, x, y)
    self:paintFade(bb)
    Draw.fill(bb, 0, 0, self.rect.w, self.rect.h, Theme.WHITE)
    self:paintHeader(bb)
    self:paintShortcuts(bb)
    if self.has_frontlight then self:paintFrontlight(bb) end
    self:paintFooter(bb)
end

function Panel:show()
    UIManager:show(self)
    UIManager:setDirty(nil, "ui", self.dimen)
end

function Panel:onClose()
    self:stopDrag()
    UIManager:unschedule(self.redrawLater)
    UIManager:close(self)
    self.fader:free()
    UIManager:setDirty(nil, "ui", self.dimen)
    return true
end

--- Closes the panel and the menu beneath, for actions that go elsewhere.
function Panel:closeAll()
    self:onClose()
    if self.close_menu then self.close_menu() end
end

function Panel:redrawArea()
    return self.rect
end

-- KOReader tells every widget when these change, from here or elsewhere
function Panel:onNetworkConnected()
    self:redraw()
end
function Panel:onNetworkDisconnected()
    self:redraw()
end
function Panel:onFrontlightStateChanged()
    self:redraw()
end

-- What's left after the targets
function Panel:onTapElse(pos)
    -- Tapping what's faded closes the panel, back to the menu
    if not pos:intersectWith(self.rect) then return self:onClose() end
    return true
end

-- The brightness or warmth control whose slider is under pos
function Panel:sliderAt(pos)
    for _i, c in ipairs(self.controls or {}) do
        if pos:intersectWith(c.slider_hit) then return c end
    end
end

-- KOReader won't turn the light on at its lowest brightness (left there by its own
-- settings, say), so turn it on at the step above
function Panel:toggleLight()
    local powerd = self.powerd
    if not self:lightOn() and (powerd.fl_intensity or powerd.fl_min) <= powerd.fl_min then
        powerd:setIntensity(powerd.fl_min + 1)
    else
        UIManager:broadcastEvent(Event:new("ToggleFrontlight"))
    end
end

function Panel:setFraction(c, f)
    local lo, hi = self:range(c.id)
    self:setValue(c.id, lo + f * (hi - lo))
end

-- Dragging a slider changes the light as it goes, at most every Throttle.INTERVAL
function Panel:onPan(_args, ges)
    if not self.dragging then
        local c = self:sliderAt(ges.pos)
        if not (c and self:controlEnabled(c)) then return true end
        self.dragging = c
    end
    self.drag_x = self.dragging.slider:clampX(ges.pos.x)
    self.drag_throttle:poke()
    return true
end
Panel.onHoldPan = Panel.onPan

function Panel:applyDrag()
    local c = self.dragging
    self:setFraction(c, c.slider:fractionAt(self.drag_x))
    self:redraw(c.rect, "a2")
end

function Panel:stopDrag()
    self.drag_throttle:cancel()
    self.dragging, self.drag_x = nil, nil
end

function Panel:endDrag(x)
    local control = self.dragging
    if not control then return true end
    self:stopDrag()
    self:setFraction(control, control.slider:fractionAt(x))
    self:redraw(control.rect)
    return true
end

function Panel:onPanRelease(_args, ges)
    return self:endDrag(ges.pos.x)
end
function Panel:onHoldRelease(_args, ges)
    return self:endDrag(ges.pos.x)
end

function Panel:onSwipe(_args, ges)
    if self.dragging then return self:endDrag((ges.end_pos or ges.pos).x) end
    local control = self:sliderAt(ges.pos)
    if control and self:controlEnabled(control) then
        self.dragging = control
        return self:endDrag((ges.end_pos or ges.pos).x)
    end
    -- Swiping up anywhere closes it, as the firmware's panel does
    if ges.direction == "north" then return self:onClose() end
    return true
end

function Panel:onHold()
    return true
end

function Panel:runAction(id)
    if id == "settings" then
        -- KOReader's settings, in place of the firmware's Settings app
        self:closeAll()
        SettingsScreen:new({ ui = self.ui }):show()
        return
    end
    if self.on_unavailable then self.on_unavailable(id) end
    self:redraw()
end

return Panel
