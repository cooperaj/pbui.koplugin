-- KOReader's slide gestures for brightness and warmth do nothing in the reader, nor its
-- frontlight toggle on any gesture (a tap in the bottom left corner by default); other
-- actions on the same gesture still run.
return function(d)
    local Device = require("device")
    local powerd = Device:getPowerDevice()
    local ui = d.reader()
    local LightGestures = require("pbui/reader/lightgestures")

    d.check(
        ui.gestures and require("pbui/base/patch").original(ui.gestures, "gestureAction"),
        "the reader's gestures are hooked"
    )
    if not powerd:isFrontlightOn() then powerd:setIntensity(50) end
    powerd:setIntensity(50)
    if Device:hasNaturalLight() then powerd:setWarmth(50) end
    d.wait(0.3)
    local page = ui.paging and ui.paging.current_page or ui.document:getCurrentPage()

    -- Up and down the left edge (brightness), then the right (warmth)
    d.swipe(30, 1300, 30, 500)
    d.wait(0.5)
    d.check(
        powerd:frontlightIntensity() == 50,
        "a swipe up leaves the brightness (" .. powerd:frontlightIntensity() .. ")"
    )
    d.swipe(30, 500, 30, 1300)
    d.wait(0.5)
    d.check(powerd:frontlightIntensity() == 50, "and down (" .. powerd:frontlightIntensity() .. ")")
    if Device:hasNaturalLight() then
        d.swipe(1234, 1300, 1234, 500)
        d.wait(0.5)
        d.check(
            powerd:frontlightWarmth() == 50,
            "and the warmth (" .. powerd:frontlightWarmth() .. ")"
        )
    end
    local now = ui.paging and ui.paging.current_page or ui.document:getCurrentPage()
    d.check(now == page, "and don't turn the page either")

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
