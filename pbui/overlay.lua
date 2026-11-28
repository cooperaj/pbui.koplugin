--[[--
The base of the plugin's own screens and dialogs, drawn over the reader: an InputContainer
that doesn't cover the whole screen (KOReader still draws what's beneath) unless a
subclass says so.
]]

local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")

local Overlay = InputContainer:extend{
    covers_fullscreen = false,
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

return Overlay
