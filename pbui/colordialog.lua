--[[--
The firmware's colour popup for Note mode's marker (ChooseColorDialog.qml, from main.qml's
openColorDialog): the palette (ColorPalette.qml, as the selection popup's) in a dialog with
the firmware's border, under the button it's for, its pointer (context_menu_pointer turned
to point up) dp(13) under the button and centred on it, the dialog's left edge dp(30) left
of that. The current colour is ringed. A tap on a colour chooses it; anywhere else closes it.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Icons = require("pbui/icons")
local Theme = require("pbui/theme")

local dp = Theme.dp

local ColorDialog = InputContainer:extend{
    name = "pbui_color_dialog",
    -- The button it's for, on the screen
    anchor = nil,
    -- The colours, by KOReader's names, and the one to ring
    colors = nil,
    current = nil,
    -- color_name -> a Blitbuffer colour, to paint it
    paint_color = nil,
    -- Called with the colour chosen, or nothing when closed without one
    on_close = nil,
}

local BORDER = 4.32           -- defaultDialogBorderThickness, in dp

function ColorDialog:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    self.dithered = true
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    local border = dp(BORDER)
    self.border = border
    -- The palette, as the selection popup's
    local btn = dp(50.13)
    local cell_w, cell_h = btn + 2 * dp(10.66), btn + 2 * dp(8.53)
    local pal_w, pal_h = math.floor(#self.colors * cell_w), math.floor(cell_h)
    local w = pal_w + 2 * (dp(10.66) + border)
    local h = pal_h + 2 * math.floor(dp(4.8) + border + 0.5)
    local a = self.anchor
    local nose_top = a.y + a.h + dp(13)
    local nose_left = a.x + math.floor(a.w / 2)
    local base = Icons.widget("context_menu_pointer")
    local iw, ih = base and base:getSize().w or dp(12), base and base:getSize().h or dp(17)
    self.pointer = { widget = Icons.turnedWidget("context_menu_pointer", 1),
        rect = Geom:new{ x = nose_left - math.floor(ih / 2), y = nose_top, w = ih, h = iw } }
    local x = math.max(dp(8), math.min(sw - w - dp(8), nose_left - dp(30)))
    self.box = Geom:new{ x = x, y = nose_top + iw - border, w = w, h = h }
    self.cells = {}
    local px = x + math.floor((w - pal_w) / 2)
    local py = self.box.y + math.floor((h - pal_h) / 2)
    for i, name in ipairs(self.colors) do
        self.cells[i] = { name = name, rect = Geom:new{ x = px + math.floor((i - 1) * cell_w), y = py,
                          w = math.floor(cell_w), h = pal_h } }
    end
    self.circle_r, self.ring_r = dp(18.13), dp(22.13)
    self.ring_w = math.max(1, dp(1.6))
end

function ColorDialog:region()
    return self.box:combine(self.pointer.rect)
end

function ColorDialog:paintTo(bb)
    local b, border = self.box, self.border
    local radius = math.floor(dp(5.3) + border / 2)
    bb:paintRoundedRect(b.x, b.y, b.w, b.h, Theme.BLACK, radius)
    bb:paintRoundedRect(b.x + border, b.y + border, b.w - 2 * border, b.h - 2 * border, Theme.WHITE, math.max(0, radius - border))
    for _, c in ipairs(self.cells) do
        local r = c.rect
        local cx, cy = r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)
        if c.name == self.current then
            bb:paintCircle(cx, cy, self.ring_r, Theme.BLACK)
            bb:paintCircle(cx, cy, self.ring_r - self.ring_w, Theme.WHITE)
        end
        bb:paintCircle(cx, cy, self.circle_r, self.paint_color(c.name))
    end
    if self.pointer.widget then
        self.pointer.widget:paintTo(bb, self.pointer.rect.x, self.pointer.rect.y)
    end
end

function ColorDialog:show()
    UIManager:show(self, "ui", self:region())
end

function ColorDialog:close(color)
    if self.closed then return true end
    self.closed = true
    UIManager:close(self, "ui", self:region())
    if self.on_close then self.on_close(color) end
    return true
end

function ColorDialog:onClose() return self:close() end

function ColorDialog:onTap(_, ges)
    local pos = ges.pos
    for _, c in ipairs(self.cells) do
        local r = c.rect
        if pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h then
            return self:close(c.name)
        end
    end
    return self:close()
end

return ColorDialog
