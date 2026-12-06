--[[--
The firmware's colour popup for Note mode's marker (ChooseColorDialog.qml, from main.qml's
openColorDialog): the palette (ColorPalette.qml, as the selection popup's) in a dialog with
the firmware's border, under the button it's for, its pointer (context_menu_pointer turned
to point up) dp(13) under the button and centred on it, the dialog's left edge dp(30) left
of that. The current colour is ringed. A tap on a colour chooses it; anywhere else closes it.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Overlay = require("pbui/base/overlay")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local ColorDialog = Overlay:extend {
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

local BORDER = 4.32 -- defaultDialogBorderThickness, in dp

function ColorDialog:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    self.dithered = true
    self:keys { Close = "Back" }
    local border = dp(BORDER)
    self.border = border
    -- The palette, as the selection popup's
    local button_size = dp(50.13)
    local cell_w, cell_h = button_size + 2 * dp(10.66), button_size + 2 * dp(8.53)
    local pal_w, pal_h = math.floor(#self.colors * cell_w), math.floor(cell_h)
    local w = pal_w + 2 * (dp(10.66) + border)
    local h = pal_h + 2 * math.floor(dp(4.8) + border + 0.5)
    local anchor = self.anchor
    local nose_top = anchor.y + anchor.h + dp(13)
    local nose_left = anchor.x + math.floor(anchor.w / 2)
    local base = Icons.size("context_menu_pointer", dp(12), dp(17))
    local base_w, base_h = base.w, base.h
    self.pointer = {
        widget = Icons.turnedWidget("context_menu_pointer", 1),
        rect = Geom:new {
            x = nose_left - math.floor(base_h / 2),
            y = nose_top,
            w = base_h,
            h = base_w,
        },
    }
    local x = math.max(dp(8), math.min(screen_w - w - dp(8), nose_left - dp(30)))
    self.box = Geom:new { x = x, y = nose_top + base_w - border, w = w, h = h }
    self.cells = {}
    local palette_x = x + math.floor((w - pal_w) / 2)
    local palette_y = self.box.y + math.floor((h - pal_h) / 2)
    for i, name in ipairs(self.colors) do
        self.cells[i] = {
            name = name,
            rect = Geom:new {
                x = palette_x + math.floor((i - 1) * cell_w),
                y = palette_y,
                w = math.floor(cell_w),
                h = pal_h,
            },
        }
    end
    -- A tap on a colour chooses it
    self.targets = {}
    for i, cell in ipairs(self.cells) do
        self.targets[i] = {
            rect = cell.rect,
            hit = Overlay.halfOpen(cell.rect),
            plain = true,
            action = function()
                self:close(cell.name)
            end,
        }
    end
    self:listen { "tap" }
end

function ColorDialog:region()
    return self.box:combine(self.pointer.rect)
end

function ColorDialog:paintTo(bb)
    local box, border = self.box, self.border
    Draw.dialogFrame(bb, box, border)
    for _index, cell in ipairs(self.cells) do
        Draw.swatch(bb, cell.rect, self.paint_color(cell.name), cell.name == self.current)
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

function ColorDialog:onClose()
    return self:close()
end

-- Anywhere else closes it
function ColorDialog:onTapElse()
    return self:close()
end

return ColorDialog
