-- KOReader's own light slides and frontlight toggle are taken out of its gestures; others still run
return function(d)
    local Device = require("device")
    local powerd = Device:getPowerDevice()
    local ui = d.reader()
    local LightGestures = require("pbui/reader/lightgestures")

    d.check(
        ui.gestures and require("pbui/base/patch").original(ui.gestures, "gestureAction"),
        "the reader's gestures are hooked"
    )
    powerd:setIntensity(50)
    d.wait(0.3)

    -- A slide's other actions are kept, in their order
    local list = {
        increase_frontlight = 0,
        toggle_bookmark = true,
        decrease_frontlight_warmth = 0,
        settings = {
            order = { "increase_frontlight", "toggle_bookmark", "decrease_frontlight_warmth" },
        },
    }
    local slide = { ges = "swipe" }
    local out, none_left = LightGestures.filter(list, slide)
    d.check(
        out
            and not none_left
            and out.toggle_bookmark
            and not out.increase_frontlight
            and not out.decrease_frontlight_warmth
            and #out.settings.order == 1,
        "a mixed slide keeps its other actions"
    )
    d.check(#list.settings.order == 3, "without changing KOReader's settings")
    d.check(
        LightGestures.filter({ toggle_bookmark = true }, slide) == nil,
        "a slide without the light's is left alone"
    )

    -- Taps: the toggle taken out, the rest kept
    local tap = { ges = "tap" }
    out, none_left = LightGestures.filter({ toggle_frontlight = true }, tap)
    d.check(out and none_left, "a tap's toggle taken out")
    d.check(
        LightGestures.filter({ increase_frontlight = 0 }, tap) == nil,
        "a tap's other light actions kept"
    )
    out = LightGestures.filter({ toggle_frontlight = true, toggle_bookmark = true }, tap)
    d.check(out and out.toggle_bookmark and not out.toggle_frontlight, "and its other actions")

    -- The bottom left corner, as KOReader's default has it: the light left as it was
    local corner = ui.gestures.gestures.tap_left_bottom_corner
    ui.gestures.gestures.tap_left_bottom_corner = { toggle_frontlight = true }
    local on = powerd:isFrontlightOn()
    d.tap(8, require("device").screen:getHeight() - 8)
    d.wait(1)
    d.check(
        powerd:isFrontlightOn() == on and powerd:frontlightIntensity() == 50,
        "a tap in the bottom left corner leaves the light (" .. powerd:frontlightIntensity() .. ")"
    )
    ui.gestures.gestures.tap_left_bottom_corner = corner
end
