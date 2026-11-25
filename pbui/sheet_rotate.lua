--[[--
The Rotate sheet: four tiles, one for each way up, and on devices with a motion sensor an
Auto switch. The chosen way up shows its tile inverted; with Auto on, none is chosen.

Layout from the firmware's RotateGSensor.qml (Rotate.qml without a sensor). Choosing a tile
turns Auto off, as the firmware does.
]]

local Geom = require("ui/geometry")
local _ = require("gettext")

local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Options = require("pbui/options")
local Theme = require("pbui/theme")

local dp = Theme.dp
local hit = require("pbui/sheet").hit

local RotateTab = {}
RotateTab.__index = RotateTab

function RotateTab:new(ui)
    return setmetatable({
        id = "rotate",
        icon = "ci_rotate_gsensor",
        label = _("Rotate"),
        ui = ui,
        auto = Options.hasAutoRotation(),
    }, self)
end

function RotateTab:tileIcon(mode, chosen)
    local name = "rotate_" .. mode .. (self.auto and "_g" or "")
    return chosen and name .. "_inv" or name
end

function RotateTab:layout(body)
    self.body = body
    local tile = Icons.widget(self:tileIcon(0))
    local size = tile and tile:getSize() or Geom:new{ w = dp(83), h = dp(119) }
    local edge = dp(20) + dp(11)
    local right = body.w - edge

    -- Auto at the right: its name, then the switch
    self.auto_rect = nil
    if self.auto then
        local switch = Icons.widget("switch_on")
        local sw = switch and switch:getSize() or Geom:new{ w = 0, h = 0 }
        self.auto_text = _("Auto")
        local tw = Draw.textWidth(self.auto_text, Theme.face("body"))
        local cy = body.y + math.floor(body.h / 2)
        self.switch_rect = Geom:new{ x = right - sw.w, y = cy - math.floor(sw.h / 2), w = sw.w, h = sw.h }
        self.auto_text_rect = Geom:new{ x = self.switch_rect.x - math.floor(dp(17) / 2) - tw, y = body.y, w = tw, h = body.h }
        self.auto_rect = Geom:new{ x = self.auto_text_rect.x, y = body.y, w = right - self.auto_text_rect.x, h = body.h }
        right = self.auto_rect.x
    end

    -- The tiles share the rest evenly
    local gap = math.max(0, math.floor((right - edge - 4 * size.w) / (self.auto and 4 or 3)))
    local y = body.y + math.floor((body.h - size.h) / 2)
    self.tiles = {}
    for mode = 0, 3 do
        self.tiles[mode + 1] = { mode = mode, rect = Geom:new{ x = edge + mode * (size.w + gap), y = y, w = size.w, h = size.h } }
    end
end

function RotateTab:paintTo(bb)
    local auto = self.auto and Options.autoRotation()
    local current = self.chosen or Options.rotation()
    for _, t in ipairs(self.tiles) do
        Draw.icon(bb, self:tileIcon(t.mode, not auto and t.mode == current), t.rect)
    end
    if self.auto_rect then
        Draw.text(bb, self.auto_text, Theme.face("body"), self.auto_text_rect, "left")
        Draw.icon(bb, auto and "switch_on" or "switch_off", self.switch_rect)
    end
end

function RotateTab:onTap(pos)
    for _, t in ipairs(self.tiles) do
        if hit(t.rect, pos) then
            local auto = self.auto and Options.autoRotation()
            if t.mode == Options.rotation() and not auto then return end
            -- The tile first, then the screen turns
            self.chosen = t.mode
            self.sheet:press(self.body, function()
                self.chosen = nil
                if auto then Options.setAutoRotation(self.ui, false) end
                Options.setRotation(self.ui, t.mode)
                self.sheet:redraw()
            end)
            return
        end
    end
    if self.auto_rect and hit(self.auto_rect, pos) then
        Options.setAutoRotation(self.ui, not Options.autoRotation())
        self.sheet:redraw(self.body)
    end
end

return RotateTab
