--[[--
The small panel a slide on the page's edge shows: the light's setting, its bar, − and +.
Reproduces the reader's own ProgressBar.qml, placed by PageDecorator.qml; captures
`stock-light-brightness-panel*`, `stock-light-smartlight-panel`.
Detail: SilverBullet Projects/pbui/Stock reader (Gestures)
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Light = require("pbui/device/light")
local Overlay = require("pbui/base/overlay")
local Theme = require("pbui/base/theme")
local _ = require("pbui/base/l10n")

local dp, fd = Theme.dp, Theme.fromDesign

local AUTOHIDE = 3 -- seconds after the last change
local BORDER, RADIUS = dp(2.16), dp(5.4)
local BAR_H = dp(12 * 0.5495)
local BAR_BORDER = Device:hasColorScreen() and 2 or 1
local TITLE_GAP = dp(6.4)
local TITLE_FACE_POINTS = 6

local CONTROLS = {
    brightness = { title = _("Brightness"), icons = "brightness" },
    warmth = { title = _("SMARTlight"), icons = "smartlight" },
}

local LightPanel = Overlay:extend {
    name = "pbui_light_panel",
    ui = nil,
    id = nil, -- "brightness" or "warmth"
    -- Called with each gesture first: true if it was a slide's
    on_slide = nil,
    -- Called with the control's id and -1 or 1, for − and +
    on_step = nil,
    -- Called once it has gone, by itself or closed
    on_close = nil,
}

function LightPanel:init()
    self:keys { Close = "Back" }
    self.face = Theme.facePoints(TITLE_FACE_POINTS, true)
    self:layout(Screen:getWidth(), Screen:getHeight())
    self:listen { "tap" }
    self.autohide = function()
        self:onClose()
    end
end

function LightPanel:layout(screen_w, screen_h)
    local icon = Icons.size("brightness_minus_reader", dp(34))
    local pad = fd(16)
    local w = math.floor(screen_w * 0.6 + 0.5)
    local h = icon.h + 2 * pad + 2 * BORDER
    local x, y = math.floor((screen_w - w) / 2), math.floor(screen_h * 0.2 + 0.5)
    self.dimen = Geom:new { x = x, y = y, w = w, h = h }

    local side = icon.w + 2 * pad
    local bar_x = x + BORDER + side
    local bar_w = w - 2 * (BORDER + side)
    -- The bar centred three quarters of the way down inside the border, as Qt's layout puts
    -- it in the captures, and the title's line above it
    local inner_h = h - 2 * BORDER
    local bar_y = y + BORDER + math.floor(inner_h * 3 / 4 - BAR_H / 2)
    local title_h = Theme.faceLineHeight(self.face)
    self.title_rect =
        Geom:new { x = bar_x, y = bar_y - title_h - TITLE_GAP, w = bar_w, h = title_h }
    self.bar_rect = Geom:new { x = bar_x, y = bar_y, w = bar_w, h = BAR_H }

    local function button(id, left, step)
        return {
            id = id,
            rect = Geom:new { x = left + pad, y = y + BORDER + pad, w = icon.w, h = icon.h },
            hit = Geom:new { x = left, y = y, w = side, h = h },
            action = function()
                self.on_step(self.id, step)
            end,
        }
    end
    self.targets = {
        button("minus", x + BORDER, -1),
        button("plus", x + w - BORDER - side, 1),
    }
end

function LightPanel:paintTo(bb)
    Draw.dialogFrame(bb, self.dimen, BORDER, RADIUS)
    local control = CONTROLS[self.id]
    for _index, target in ipairs(self.targets) do
        local pressed = self.pressed == target.id and "_inv" or ""
        Draw.icon(bb, control.icons .. "_" .. target.id .. pressed .. "_reader", target.rect)
    end
    Draw.text(
        bb,
        string.format("%s %d %%", control.title, self.percent),
        self.face,
        self.title_rect,
        "left"
    )
    self:paintBar(bb)
end

function LightPanel:paintBar(bb)
    local bar = self.bar_rect
    local radius = math.floor(bar.h / 2)
    Draw.dialogFrame(bb, bar, BAR_BORDER, radius)
    local filled = math.floor(bar.w * self.percent / 100 + 0.5)
    if filled <= 0 then return end
    Draw.roundedRect(bb, bar.x, bar.y, filled, bar.h, Theme.BLACK, radius)
    -- Its end is square until it reaches the bar's own
    if filled > radius and filled < bar.w - radius then
        Draw.fill(bb, bar.x + filled - radius, bar.y, radius, bar.h, Theme.BLACK)
    end
end

--- Shows the control as it is now, for AUTOHIDE seconds more; mode is the refresh's.
function LightPanel:update(id, mode)
    local percent = math.floor(Light.fraction(id) * 100 + 0.5)
    local changed = id ~= self.id or percent ~= self.percent
    self.id, self.percent = id, percent
    if not self.shown then
        self.shown = true
        UIManager:show(self, mode, self.dimen)
    elseif changed or mode ~= "a2" then
        self:redraw(self.dimen, mode)
    else
        return
    end
    UIManager:unschedule(self.autohide)
    UIManager:scheduleIn(AUTOHIDE, self.autohide)
end

-- It's the top window, so the page's input comes here. The stock reader drops what isn't
-- a slide or for the panel while it shows; here it closes the panel and goes on to the page.
function LightPanel:onGesture(ges)
    if self.on_slide(ges) then return true end
    if ges.pos and ges.pos:intersectWith(self.dimen) then
        Overlay.onGesture(self, ges)
        return true
    end
    if ges.ges == "touch" then return true end
    self:onClose()
    return self.ui:handleEvent(Event:new("Gesture", ges))
end

function LightPanel:handleEvent(event)
    if Overlay.handleEvent(self, event) then return true end
    if event.handler == "onKeyPress" or event.handler == "onKeyRepeat" then
        self:onClose()
        return self.ui:handleEvent(event)
    end
end

function LightPanel:onClose()
    if not self.shown then return true end
    self.shown = false
    UIManager:unschedule(self.autohide)
    self.on_close()
    UIManager:close(self, "ui", self.dimen)
    return true
end

return LightPanel
