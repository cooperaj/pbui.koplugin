--[[--
Takes KOReader's light slide gestures and frontlight toggle out of the reader's Gestures plugin.
Why there: DeviceListener takes the light's events before any plugin could, so they can't be stopped
later.
Detail: SilverBullet Projects/pbui/Stock reader (Gestures)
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

--- Whether a swipe up or down the page's left or right edge is free for the firmware's own
--- slide (lightslide.lua): set in KOReader to nothing, or to nothing but the light.
function LightGestures.onlyLight(ui, edge, up)
    local gestures = ui.gestures and ui.gestures.gestures
    local name = "one_finger_swipe_" .. edge .. "_edge_" .. (up and "up" or "down")
    local list = gestures and gestures[name]
    if type(list) ~= "table" or next(list) == nil then return true end
    local filtered, none_left = LightGestures.filter(list, { ges = "swipe" })
    return filtered ~= nil and none_left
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
