--[[--
KOReader's slide gestures for the light (by default a swipe up or down the left edge for
brightness, the right edge for warmth, and two-finger swipes) do nothing in the reader, nor
does its frontlight toggle on any gesture (by default a tap in the bottom left corner,
which turned the light "on" at KOReader's own level while the firmware's Auto had it on
already).

The firmware has no such gestures: the light is set from the system panel, whose Auto
boxes say whether the firmware manages it (light.lua). A swipe that changes it behind the
firmware's back is undone on exit, and it's easily made by accident.

Only those actions are taken out: brightness and warmth from slides, the toggle from any
gesture. Other actions on the same gesture still run, taps and holds keep their others, and
the frontlight dialog (from KOReader's menu, or a gesture) still sets the light by hand.
KOReader's own gesture settings are left as they are.

It's done in the reader's Gestures plugin, which looks each gesture's actions up as it's
made (Gestures:gestureAction): those of a slide are looked up without the light's.
KOReader's DeviceListener takes the light's events before any plugin could, so they can't
be stopped later.
]]

local Patch = require("pbui/base/patch")

local LightGestures = {}

-- Dispatcher actions taken out of slides: those setting the brightness or warmth, and the
-- toggle
local SLIDE_ACTIONS = {
    set_frontlight = true,
    increase_frontlight = true,
    decrease_frontlight = true,
    set_frontlight_warmth = true,
    increase_frontlight_warmth = true,
    decrease_frontlight_warmth = true,
    toggle_frontlight = true,
}

-- Taken out of every other gesture
local OTHER_ACTIONS = {
    toggle_frontlight = true,
}

-- Gesture types that slide, as GestureDetector names them
local SLIDES = {
    swipe = true,
    two_finger_swipe = true,
    multiswipe = true,
    pan = true,
    two_finger_pan = true,
}

local function isSlide(ges)
    return type(ges) == "table" and SLIDES[ges.ges] or false
end

--- The actions without those taken out for the gesture (SLIDE_ACTIONS for a slide,
--- OTHER_ACTIONS otherwise), or nil if there are none of them. `none_left` says whether
--- nothing else remains.
function LightGestures.filter(list, ges)
    if type(list) ~= "table" then return nil end
    local LIGHT_ACTIONS = isSlide(ges) and SLIDE_ACTIONS or OTHER_ACTIONS
    local found = false
    for k in pairs(list) do
        if LIGHT_ACTIONS[k] then
            found = true
            break
        end
    end
    if not found then return nil end
    local out, left = {}, 0
    for key, value in pairs(list) do
        if key == "settings" and type(value) == "table" then
            local copy = {}
            for sk, sv in pairs(value) do
                copy[sk] = sv
            end
            if type(value.order) == "table" then
                copy.order = {}
                for _i, name in ipairs(value.order) do
                    if not LIGHT_ACTIONS[name] then table.insert(copy.order, name) end
                end
            end
            out.settings = copy
        elseif not LIGHT_ACTIONS[key] then
            out[key] = value
            left = left + 1
        end
    end
    return out, left == 0
end

function LightGestures.install(ui)
    local gestures = ui and ui.gestures
    if not (gestures and gestures.gestureAction and gestures.gestures) then return end
    Patch.wrap(gestures, "gestureAction", function(original, reader_gestures, action, ges)
        local list = reader_gestures.gestures[action]
        local filtered, none_left = LightGestures.filter(list, ges)
        if not filtered then return original(reader_gestures, action, ges) end
        -- Taken, so it does nothing else either (an edge swipe doesn't turn the page)
        if none_left then return true end
        reader_gestures.gestures[action] = filtered
        local ok, result = pcall(original, reader_gestures, action, ges)
        reader_gestures.gestures[action] = list
        if not ok then error(result, 0) end
        return result
    end)
end

return LightGestures
