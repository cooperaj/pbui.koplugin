-- KOReader's slide gestures for brightness and warmth do nothing in the reader; other
-- actions on a slide still run.
return function(d)
    local Device = require("device")
    local powerd = Device:getPowerDevice()
    local ui = d.reader()
    local LightGestures = require("pbui/lightgestures")

    d.check(ui.gestures and ui.gestures.pbui_light, "the reader's gestures are hooked")
    if not powerd:isFrontlightOn() then powerd:setIntensity(50) end
    powerd:setIntensity(50)
    if Device:hasNaturalLight() then powerd:setWarmth(50) end
    d.wait(0.3)
    local page = ui.paging and ui.paging.current_page or ui.document:getCurrentPage()

    -- Up and down the left edge (brightness), then the right (warmth)
    d.swipe(30, 1300, 30, 500)
    d.wait(0.5)
    d.check(powerd:frontlightIntensity() == 50, "a swipe up leaves the brightness (" .. powerd:frontlightIntensity() .. ")")
    d.swipe(30, 500, 30, 1300)
    d.wait(0.5)
    d.check(powerd:frontlightIntensity() == 50, "and down (" .. powerd:frontlightIntensity() .. ")")
    if Device:hasNaturalLight() then
        d.swipe(1234, 1300, 1234, 500)
        d.wait(0.5)
        d.check(powerd:frontlightWarmth() == 50, "and the warmth (" .. powerd:frontlightWarmth() .. ")")
    end
    local now = ui.paging and ui.paging.current_page or ui.document:getCurrentPage()
    d.check(now == page, "and don't turn the page either")

    -- A slide's other actions are kept, in their order
    local list = { increase_frontlight = 0, toggle_bookmark = true, decrease_frontlight_warmth = 0,
        settings = { order = { "increase_frontlight", "toggle_bookmark", "decrease_frontlight_warmth" } } }
    local out, none_left = LightGestures.filter(list)
    d.check(out and not none_left and out.toggle_bookmark and not out.increase_frontlight
        and not out.decrease_frontlight_warmth and #out.settings.order == 1, "a mixed slide keeps its other actions")
    d.check(#list.settings.order == 3, "without changing KOReader's settings")
    d.check(LightGestures.filter({ toggle_bookmark = true }) == nil, "a slide without the light's is left alone")
    d.check(not LightGestures.isSlide({ ges = "tap" }), "taps keep the light's actions")
end
