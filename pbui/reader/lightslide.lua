--[[--
The firmware's light slides: a finger up or down the page's left edge sets the SMARTlight, the
right edge the brightness, shown on a small panel (lightpanel.lua).
Reproduces PageDecorator.qml (adjustFrontLight, adjustSmartLight).
Detail: SilverBullet Projects/pbui/Stock reader (Gestures)
]]

local Device = require("device")
local Screen = Device.screen

local A2 = require("pbui/device/a2")
local Light = require("pbui/device/light")
local LightGestures = require("pbui/reader/lightgestures")
local LightPanel = require("pbui/widgets/lightpanel")
local PbMessage = require("pbui/widgets/pbmessage")
local Throttle = require("pbui/base/throttle")
local _ = require("pbui/base/l10n")

local LightSlide = {}
LightSlide.__index = LightSlide

-- What ends a drag: quick ones end in a swipe, or a multiswipe if they turned back
local ENDS = { pan_release = true, swipe = true, multiswipe = true }

function LightSlide.new(ui)
    local self = setmetatable({ ui = ui }, LightSlide)
    self.throttle = Throttle.new(function()
        self:apply()
    end)
    return self
end

-- The edge a slide starts on, as KOReader's own edge swipes have it, or nil
local function edgeAt(pos)
    local x, y = pos.x / Screen:getWidth(), pos.y / Screen:getHeight()
    for edge, key in pairs { left = "DSWIPE_ZONE_LEFT_EDGE", right = "DSWIPE_ZONE_RIGHT_EDGE" } do
        local zone = G_defaults:readSetting(key)
        if x >= zone.x and x < zone.x + zone.w and y >= zone.y and y < zone.y + zone.h then
            return edge
        end
    end
end

--- Takes a gesture if it's a slide's: true if it was.
function LightSlide:onGesture(ges)
    if ges.ges == "pan" then return self:onPan(ges.start_pos or ges.pos, ges.pos) end
    if not ENDS[ges.ges] then return false end
    if ges.ges ~= "pan_release" and not self.slide then
        -- Too quick for a pan before it
        if not self:start(ges.pos, ges.end_pos or ges.pos, ges.pos.y) then return false end
    end
    if not self.slide then return false end
    self.slide.y = (ges.end_pos or ges.pos).y
    self:apply()
    self:stop()
    return true
end

function LightSlide:onPan(from, pos)
    local slide = self.slide
    -- Another finger's down since: the last slide's end never came
    if slide and (slide.start.x ~= from.x or slide.start.y ~= from.y) then
        self:stop()
        slide = nil
    end
    -- Measured from the first pan, not the touch: KOReader only sees a pan some way in, and
    -- the light would jump by that much
    if not slide then return self:start(from, pos, pos.y) end
    slide.y = pos.y
    self.throttle:poke()
    return true
end

-- Whether a drag from `from`, now at pos, is a slide, begun if so; from_y is where its
-- movement counts from
function LightSlide:start(from, pos, from_y)
    if not Device:hasFrontlight() then return false end
    local dx, dy = pos.x - from.x, pos.y - from.y
    if math.abs(dy) <= math.abs(dx) then return false end
    local edge = edgeAt(from)
    if not edge then return false end
    local up = dy < 0
    -- Set in KOReader to do something else: left to do it
    if not LightGestures.onlyLight(self.ui, edge, up) then return false end
    local id = edge == "left" and Device:hasNaturalLight() and "warmth" or "brightness"
    if not self:ready(id, up) then return true end
    self.slide = { id = id, start = from, from_y = from_y, y = pos.y, value = Light.fraction(id) }
    self.throttle:poke()
    return true
end

-- True if it's asked, not skipped
local function ask(args)
    args.icon = "icon_frontlight"
    return PbMessage.question(args) ~= nil
end

-- Whether the light can be set by hand now, asking first if it's off or on Auto. The slide
-- that raised a question ends there, as the firmware's does; the next one sets the light.
function LightSlide:ready(id, up)
    if not Light.isOn() then
        if not up then return false end
        self:closePanel()
        -- Lit while it asks, as the firmware's
        Light.turnOn()
        local asked = ask {
            text = _("Do you want to turn on frontlight?"),
            on_no = Light.turnOff,
            skippable = true,
        }
        if asked then return false end
    end
    if Light.hasAuto(id, self.ui) and Light.isAuto(id, self.ui) then
        self:closePanel()
        local text =
            _("Frontlight brightness is currently in automatic mode. Switch to manual control?")
        if id == "warmth" then
            text = _("SMARTlight is currently in automatic mode. Switch to manual control?")
        end
        local asked = ask {
            text = text,
            on_yes = function()
                Light.setAuto(id, false, self.ui)
            end,
            skippable = true,
        }
        if asked then return false end
    end
    return true
end

-- Brightness lowered below its lowest. Asked even when interactions are streamlined: a slide
-- that only went too far would put the light out
function LightSlide:askOff()
    self:stop()
    self:closePanel()
    ask {
        text = _("Do you want to turn off frontlight?"),
        on_yes = Light.turnOff,
    }
end

-- The whole screen's height is the whole range
function LightSlide:apply()
    local slide = self.slide
    if not slide then return end
    local value = slide.value + (slide.from_y - slide.y) / Screen:getHeight()
    if slide.id == "brightness" and value < 0 and Light.isLowest() then return self:askOff() end
    Light.setFraction(slide.id, value)
    A2.begin()
    self:showPanel(slide.id, "a2")
end

function LightSlide:step(id, by)
    if id == "brightness" and by < 0 and Light.isLowest() then return self:askOff() end
    Light.step(id, by)
    self:showPanel(id, "ui")
end

function LightSlide:showPanel(id, mode)
    if not self.panel then
        self.panel = LightPanel:new {
            ui = self.ui,
            on_slide = function(ges)
                return self:onGesture(ges)
            end,
            on_step = function(control, by)
                self:step(control, by)
            end,
            on_close = function()
                self.panel = nil
                -- The finger may still be down: its next move shows the panel, and starts
                -- the quick updates, again
                A2.finish()
            end,
        }
    end
    self.panel:update(id, mode)
end

-- The finger lifted: the panel drawn properly, and left to hide by itself
function LightSlide:stop()
    if not self.slide then return end
    local id = self.slide.id
    self.slide = nil
    self.throttle:cancel()
    A2.finish()
    if self.panel then self.panel:update(id, "ui") end
end

function LightSlide:closePanel()
    if self.panel then self.panel:onClose() end
end

--- Ends any slide and its panel: the screen turning, the device going to sleep, the book
--- closing.
function LightSlide:close()
    self.slide = nil
    self.throttle:cancel()
    self:closePanel()
    A2.finish()
end

return LightSlide
