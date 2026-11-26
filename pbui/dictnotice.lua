--[[--
The firmware's message on entering dictionary mode (DictionaryModeNotification.qml): the
page faded (#80FFFFFF) and, centred, a dialog dp(400) wide with the firmware's border
(defaultDialogBorderThickness, dp(4.32), rounded): "Dictionary mode" in BodyBold with ×,
over a line dp(10) in from either side; the dictionary icon dp(44) below; the message
dp(5) under it, centred; a line across dp(44) below; and "Got it. Do not show this message
again" with its box. A tap anywhere, or ×, closes it; with the box ticked, it isn't shown
again.

The firmware says "translate"; the message says "look it up", as KOReader does.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Theme = require("pbui/theme")

local dp = Theme.dp

local DictNotice = InputContainer:extend{
    name = "pbui_dict_notice",
    -- Called with true when "don't show again" was ticked
    on_close = nil,
}

local function size(name)
    local w = Icons.widget(name)
    return w and w:getSize() or Geom:new{ w = Theme.icon_size, h = Theme.icon_size }
end

function DictNotice:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.checked = false
    local w = math.min(sw - dp(30), dp(400))
    local inset = dp(10)
    local border = dp(4.32)
    self.border = border
    local inner = w - 2 * inset
    self.message = TextBoxWidget:new{
        text = _("Dictionary mode is on.\nTap a word to look it up."),
        face = Theme.face("body"), width = inner, alignment = "center",
    }
    self.check_text = TextBoxWidget:new{
        text = _("Got it. Do not show this message again"),
        face = Theme.face("body"), width = inner - dp(3) - size("checkbox_off").w - dp(4),
    }
    local icon = size("desktop_app_dictionary")
    local close = size("close")
    -- Laid out from the dialog's top
    local y = dp(10)
    self.header = { y = y, h = dp(47), inset = inset }
    self.close_rel = Geom:new{ x = w - inset - close.w, y = y + dp(47) - dp(4) - close.h, w = close.w, h = close.h }
    y = y + dp(47)
    self.line1_y = y
    y = y + 1 + dp(44)
    self.icon_rel = Geom:new{ x = math.floor((w - icon.w) / 2), y = y, w = icon.w, h = icon.h }
    y = y + icon.h + dp(5)
    self.message_y = y
    y = y + self.message:getSize().h + dp(44)
    self.line2_y = y
    y = y + 1 + dp(2)
    local check_h = math.max(dp(54), self.check_text:getSize().h)
    self.check_rel = Geom:new{ x = inset, y = y, w = inner, h = check_h }
    y = y + check_h + border
    self.dialog = Geom:new{ x = math.floor((sw - w) / 2), y = math.floor((sh - y) / 2), w = w, h = y }
end

function DictNotice:paintTo(bb)
    if not self.faded then
        Draw.lighten(bb, 0, 0, self.dimen.w, self.dimen.h, 0.5)
        self.faded = true
    end
    local d = self.dialog
    local border = self.border
    local radius = math.floor(dp(5.3) + border / 2)
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, Theme.BLACK, radius)
    bb:paintRoundedRect(d.x + border, d.y + border, d.w - 2 * border, d.h - 2 * border, Theme.WHITE, math.max(0, radius - border))
    local inset = self.header.inset
    -- The title, at the bottom of its row
    local tf = Theme.face("body", true)
    local th = math.floor(tf.size * 1.4)
    Draw.text(bb, _("Dictionary mode"), tf, Geom:new{ x = d.x + inset + dp(13), y = d.y + self.header.y + self.header.h - dp(10) - th,
        w = self.close_rel.x - inset - dp(13), h = th }, "left")
    local c = self.close_rel
    Draw.icon(bb, self.pressed == "close" and "close_inv" or "close", Geom:new{ x = d.x + c.x, y = d.y + c.y, w = c.w, h = c.h })
    Draw.fill(bb, d.x + inset, d.y + self.line1_y, d.w - 2 * inset, 1, Theme.BLACK)
    local i = self.icon_rel
    Draw.icon(bb, "desktop_app_dictionary", Geom:new{ x = d.x + i.x, y = d.y + i.y, w = i.w, h = i.h })
    self.message:paintTo(bb, d.x + inset, d.y + self.message_y)
    Draw.fill(bb, d.x + border, d.y + self.line2_y, d.w - 2 * border, 1, Theme.BLACK)
    local r = self.check_rel
    local box = size("checkbox_off")
    Draw.icon(bb, self.checked and "checkbox_on" or "checkbox_off",
        Geom:new{ x = d.x + r.x + dp(3), y = d.y + r.y, w = box.w, h = r.h })
    local ct = self.check_text
    ct:paintTo(bb, d.x + r.x + dp(3) + box.w + dp(4), d.y + r.y + math.floor((r.h - ct:getSize().h) / 2))
end

function DictNotice:show()
    UIManager:show(self)
    UIManager:setDirty(self, "ui")
end

function DictNotice:onClose()
    if self.closed then return true end
    self.closed = true
    UIManager:close(self, "ui")
    self.message:free()
    self.check_text:free()
    if self.on_close then self.on_close(self.checked) end
    return true
end

function DictNotice:onTap(_, ges)
    local d = self.dialog
    local pos = ges.pos
    local function inside(r)
        return pos.x >= d.x + r.x and pos.x < d.x + r.x + r.w and pos.y >= d.y + r.y and pos.y < d.y + r.y + r.h
    end
    if inside(self.check_rel) then
        -- The box (and its text) ticks and unticks
        self.checked = not self.checked
        UIManager:setDirty(self, "ui", Geom:new{ x = d.x + self.check_rel.x, y = d.y + self.check_rel.y, w = self.check_rel.w, h = self.check_rel.h })
        return true
    end
    local within = pos.x >= d.x and pos.x < d.x + d.w and pos.y >= d.y and pos.y < d.y + d.h
    if within and not inside(self.close_rel) then return true end
    -- × or anywhere outside it closes it
    return self:onClose()
end

return DictNotice
