--[[--
The Rotate sheet: four tiles, one for each way up, and on devices with a motion sensor an
Auto switch. The chosen way up shows its tile inverted; with Auto on, none is chosen.

Layout from the firmware's RotateGSensor.qml (Rotate.qml without a sensor). Choosing a tile
turns Auto off, as the firmware does.

The firmware's icons count their quarter turns the other way from KOReader's rotation
modes, so the two landscape tiles (icons 1 and 3) set modes 3 and 1.

Each icon pictures the screen as that tile would leave it, so the firmware turns all four
with the screen (refreshChoosed: a quarter turn anticlockwise for each icon the current
way up is along), and in landscape spaces them by their turned width (inside_margin).
]]

local Geom = require("ui/geometry")
local _ = require("gettext")

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

-- KOReader's rotation mode for each tile, in the order of the firmware's icons
local TILE_MODES = { [0] = 0, 3, 2, 1 }

local RotateTab = Overlay.withTargets {}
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

function RotateTab:tileIcon(n, chosen)
    local name = "rotate_" .. n .. (self.auto and "_g" or "")
    return chosen and name .. "_inv" or name
end

-- Quarter turns clockwise for the icons, for the way the screen is up now
local function tileTurn()
    local mode = Options.rotation()
    for n = 0, 3 do
        if TILE_MODES[n] == mode then return (4 - n) % 4 end
    end
    return 0
end

function RotateTab:layout(body)
    self.body = body
    local size = Icons.size(self:tileIcon(0), dp(83), dp(119))
    if tileTurn() % 2 == 1 then size = { w = size.h, h = size.w } end
    local edge = dp(20) + dp(11)
    local right = body.w - edge

    -- Auto at the right: its name, then the switch
    self.auto_rect = nil
    if self.auto then
        local switch_size = Icons.size("switch_on", 0)
        self.auto_text = _("Auto")
        local text_w = Draw.textWidth(self.auto_text, Theme.face("body"))
        local center_y = body.y + math.floor(body.h / 2)
        self.switch_rect = Geom:new {
            x = right - switch_size.w,
            y = center_y - math.floor(switch_size.h / 2),
            w = switch_size.w,
            h = switch_size.h,
        }
        self.auto_text_rect = Geom:new {
            x = self.switch_rect.x - math.floor(dp(17) / 2) - text_w,
            y = body.y,
            w = text_w,
            h = body.h,
        }
        self.auto_rect = Geom:new {
            x = self.auto_text_rect.x,
            y = body.y,
            w = right - self.auto_text_rect.x,
            h = body.h,
        }
        right = self.auto_rect.x - edge
    end

    -- The tiles share the rest evenly
    local gap = math.max(0, math.floor((right - edge - 4 * size.w) / 3))
    local y = body.y + math.floor((body.h - size.h) / 2)
    self.tiles = {}
    for turn = 0, 3 do
        self.tiles[turn + 1] = {
            icon = turn,
            mode = TILE_MODES[turn],
            rect = Geom:new { x = edge + turn * (size.w + gap), y = y, w = size.w, h = size.h },
        }
    end
    self:layoutTargets()
end

-- What a tap takes, in the order they're tried: the tiles (not the chosen one, unless Auto
-- has it unchosen), then the Auto switch, which shows no press.
-- A tile shows chosen (self.chosen) while pressed.
function RotateTab:layoutTargets()
    self.targets = {}
    for _i, tile in ipairs(self.tiles) do
        table.insert(self.targets, {
            id = tile.mode,
            field = "chosen",
            rect = self.body,
            hit = tile.rect,
            enabled = function()
                return tile.mode ~= Options.rotation() or (self.auto and Options.autoRotation())
            end,
            action = function()
                -- The tile first, then the screen turns
                local auto = self.auto and Options.autoRotation()
                if auto then Options.setAutoRotation(self.ui, false) end
                Options.setRotation(self.ui, tile.mode)
                self.sheet:redraw()
            end,
        })
    end
    if self.auto_rect then
        table.insert(self.targets, {
            rect = self.auto_rect,
            plain = true,
            action = function()
                Options.setAutoRotation(self.ui, not Options.autoRotation())
                self.sheet:redraw(self.body)
            end,
        })
    end
end

function RotateTab:paintTo(bb)
    local auto = self.auto and Options.autoRotation()
    local current = self.chosen or Options.rotation()
    local turn = tileTurn()
    for _index, t in ipairs(self.tiles) do
        Draw.icon(bb, self:tileIcon(t.icon, not auto and t.mode == current), t.rect, turn)
    end
    if self.auto_rect then
        Draw.text(bb, self.auto_text, Theme.face("body"), self.auto_text_rect, "left")
        Draw.icon(bb, auto and "switch_on" or "switch_off", self.switch_rect)
    end
end

return RotateTab
