--[[--
KOReader's slide gestures for the light (by default a swipe up or down the left edge for
brightness, the right edge for warmth, and two-finger swipes) do nothing in the reader.

The firmware has no such gestures: the light is set from the system panel, whose Auto
boxes say whether the firmware manages it (light.lua). A swipe that changes it behind the
firmware's back is undone on exit, and it's easily made by accident.

Only slides are taken out, and only their brightness and warmth actions: other actions on
the same gesture still run, taps and holds keep theirs, and the frontlight dialog (from
KOReader's menu, or a gesture) still sets the light by hand. KOReader's own gesture
settings are left as they are.

It's done in the reader's Gestures plugin, which looks each gesture's actions up as it's
made (Gestures:gestureAction): those of a slide are looked up without the light's.
KOReader's DeviceListener takes the light's events before any plugin could, so they can't
be stopped later.
]]

local LightGestures = {}

-- Dispatcher actions that set the brightness or warmth
local LIGHT_ACTIONS = {
    set_frontlight = true,
    increase_frontlight = true,
    decrease_frontlight = true,
    set_frontlight_warmth = true,
    increase_frontlight_warmth = true,
    decrease_frontlight_warmth = true,
}

-- Gesture types that slide, as GestureDetector names them
local SLIDES = {
    swipe = true,
    two_finger_swipe = true,
    multiswipe = true,
    pan = true,
    two_finger_pan = true,
}

function LightGestures.isSlide(ges)
    return type(ges) == "table" and SLIDES[ges.ges] or false
end

--- The actions without the light's, or nil if there are none of them. `none_left` says
--- whether nothing else remains.
function LightGestures.filter(list)
    if type(list) ~= "table" then return nil end
    local found = false
    for k in pairs(list) do
        if LIGHT_ACTIONS[k] then found = true break end
    end
    if not found then return nil end
    local out, left = {}, 0
    for k, v in pairs(list) do
        if k == "settings" and type(v) == "table" then
            local s = {}
            for sk, sv in pairs(v) do s[sk] = sv end
            if type(v.order) == "table" then
                s.order = {}
                for _i, name in ipairs(v.order) do
                    if not LIGHT_ACTIONS[name] then table.insert(s.order, name) end
                end
            end
            out.settings = s
        elseif not LIGHT_ACTIONS[k] then
            out[k] = v
            left = left + 1
        end
    end
    return out, left == 0
end

function LightGestures.install(ui)
    local gestures = ui and ui.gestures
    if not (gestures and gestures.gestureAction and gestures.gestures) or gestures.pbui_light then return end
    gestures.pbui_light = true
    local own = gestures.gestureAction
    gestures.gestureAction = function(g, action, ges)
        local list = g.gestures[action]
        local filtered, none_left = nil, false
        if LightGestures.isSlide(ges) then filtered, none_left = LightGestures.filter(list) end
        if not filtered then return own(g, action, ges) end
        -- Taken, so it does nothing else either (an edge swipe doesn't turn the page)
        if none_left then return true end
        g.gestures[action] = filtered
        local ok, result = pcall(own, g, action, ges)
        g.gestures[action] = list
        if not ok then error(result, 0) end
        return result
    end
end

return LightGestures
