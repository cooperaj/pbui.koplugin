--[[--
The base of the plugin's own screens and dialogs, drawn over the reader: an InputContainer
that doesn't cover the whole screen (KOReader still draws what's beneath) unless a
subclass says so.
]]

local Device = require("device")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")

local Overlay = InputContainer:extend{
    covers_fullscreen = false,
    press_delay = 0.1, -- seconds the pressed look shows before the action
}

-- "hold_pan" -> "HoldPan"
local function eventName(gesture)
    return (gesture:gsub("^%l", string.upper):gsub("_(%l)", string.upper))
end

--- Takes the named gestures ("tap", "hold_pan"...) anywhere over self.dimen, each as its
--- event (onTap, onHoldPan...).
function Overlay:listen(gestures)
    local events = {}
    for _i, gesture in ipairs(gestures) do
        events[eventName(gesture)] = { GestureRange:new{ ges = gesture, range = self.dimen } }
    end
    self.ges_events = events
end

--- On devices with keys, sends each event for its group of keys: keys{ Close = "Back",
--- NextPage = "PgFwd" } (the groups are Device.input.group's).
function Overlay:keys(events)
    if not Device:hasKeys() then return end
    local key_events = {}
    for event, group in pairs(events) do
        key_events[event] = { { Device.input.group[group] } }
    end
    self.key_events = key_events
end

--- What the overlay draws on, redrawn by default: the whole widget, unless a subclass
--- covers less.
function Overlay:redrawArea()
    return self.dimen
end

--- Redraws rect (by default the overlay's area) with refresh mode (by default "ui").
function Overlay:redraw(rect, mode)
    UIManager:setDirty(self, function() return mode or "ui", rect or self:redrawArea() end)
end

--- A control's pressed look, then its action: set(true) and rect drawn at once ("fast"),
--- then after press_delay, set(false) and the action, which may take a while.
function Overlay:pressWith(set, rect, action)
    set(true)
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(self.press_delay, function()
        set(false)
        action()
    end)
    return true
end

--- pressWith, the pressed control's id in self.pressed meanwhile.
function Overlay:press(id, rect, action)
    return self:pressWith(function(on) self.pressed = on and id or nil end, rect, action)
end

-- Night mode draws the screen beneath again in the other colours: a fade kept of it
-- (pbui/fade.lua) is out of date
function Overlay:onToggleNightMode()
    if self.fader then self.fader:free() end
end
Overlay.onSetNightMode = Overlay.onToggleNightMode

return Overlay
