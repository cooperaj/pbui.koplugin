-- The light's slides at the page's edges: SMARTlight on the left, brightness on the right
return function(d)
    local Device = require("device")
    local Light = require("pbui/device/light")
    local UIManager = require("ui/uimanager")
    local powerd = Device:getPowerDevice()
    local ui = d.reader()
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function panelShown()
        return top().name == "pbui_light_panel"
    end
    local function near(a, b)
        return math.abs(a - b) <= 1
    end
    local page = ui.document:getCurrentPage()

    -- Stand-ins for Auto, which the emulator has none of its own for brightness
    local auto = { brightness = false, warmth = false }
    Light.hasAuto = function()
        return true
    end
    Light.isAuto = function(id)
        return auto[id]
    end
    Light.setAuto = function(id, on)
        auto[id] = on
    end

    powerd:setIntensity(50)
    powerd:setWarmth(50)
    d.wait(0.3)

    -- The right edge: up 336 px, a fifth of the screen, counted from the first pan (67 px in)
    d.drag(1234, 1200, 1234, 864)
    d.wait(0.2)
    d.check(panelShown() and top().id == "brightness", "a slide up the right edge shows brightness")
    d.check(
        near(powerd:frontlightIntensity(), 66),
        "and raises it (" .. powerd:frontlightIntensity() .. ")"
    )
    d.check(powerd:frontlightWarmth() == 50, "not the warmth")
    -- Its panel, as captured from the stock reader
    local b, bar = top().dimen, top().bar_rect
    d.check(
        b.x == 253 and b.y == 336 and b.w == 758 and b.h == 122,
        string.format("the panel's place: %d, %d, %d x %d", b.x, b.y, b.w, b.h)
    )
    d.check(
        bar.x == 370 and bar.y == 418 and bar.w == 524 and bar.h == 14,
        string.format("the bar's: %d, %d, %d x %d", bar.x, bar.y, bar.w, bar.h)
    )
    d.release(1234, 864)
    d.check(panelShown(), "it stays after the finger lifts")
    powerd:setIntensity(45)
    top():update("brightness", "ui")
    d.shot("light-brightness")

    -- + and −
    local plus = top().targets[2].rect
    d.tap(plus.x + 30, plus.y + 30)
    d.check(powerd:frontlightIntensity() == 46 and panelShown(), "+ adds one")
    local minus = top().targets[1].rect
    d.tap(minus.x + 30, minus.y + 30)
    d.check(powerd:frontlightIntensity() == 45 and panelShown(), "− takes it off")

    -- The left edge while it shows, then away by itself
    d.pan(30, 500, 30, 836)
    d.check(top().id == "warmth", "a slide down the left edge shows SMARTlight")
    d.check(
        near(powerd:frontlightWarmth(), 34),
        "and lowers it (" .. powerd:frontlightWarmth() .. ")"
    )
    d.shot("light-smartlight")
    d.wait(3.2)
    d.check(not panelShown(), "gone 3 s after the last change")

    -- A quick one, with no pan first, and one that turned back
    d.swipe(1234, 1200, 1234, 1032)
    d.check(near(powerd:frontlightIntensity(), 55), "a quick slide too")
    d.check(ui.document:getCurrentPage() == page, "and no page turned")

    -- A tap elsewhere closes the panel and still does what it does
    d.tap(632, 840)
    d.wait(0.5)
    d.check(top().name == "pbui_menu", "a tap on the page goes on to it")
    top():onClose()
    d.wait(0.5)

    -- Not slides: across from the edge, or up the middle
    powerd:setIntensity(50)
    d.drag(1234, 800, 900, 780)
    d.release(900, 780)
    d.check(not panelShown() and powerd:frontlightIntensity() == 50, "a drag across isn't one")
    d.pan(632, 1200, 632, 900)
    d.check(not panelShown() and powerd:frontlightIntensity() == 50, "nor one up the middle")

    -- The edge set to something else in KOReader is left to it
    local gestures = ui.gestures.gestures
    local was = gestures.one_finger_swipe_right_edge_up
    gestures.one_finger_swipe_right_edge_up = { toggle_bookmark = true }
    d.pan(1234, 1200, 1234, 900)
    d.check(
        not panelShown() and powerd:frontlightIntensity() == 50,
        "nor one KOReader has a use for"
    )
    gestures.one_finger_swipe_right_edge_up = was

    -- On Auto, streamlined: straight to the slide
    auto.brightness = true
    d.pan(1234, 1200, 1234, 864)
    d.check(not auto.brightness and panelShown(), "a slide takes it off Auto")
    d.wait(3.2)

    d.withPrompts(function()
        for id, x in pairs { warmth = 30, brightness = 1234 } do
            auto[id] = true
            local before = Light.value(id)
            d.pan(x, 1200, x, 864)
            d.check(top().name == "pbui_question", id .. " on Auto asks first")
            d.shot("light-auto-" .. id)
            d.button(top(), 1)
            d.check(auto[id] and Light.value(id) == before, "No leaves it on Auto")
            d.pan(x, 1200, x, 864)
            d.button(top(), 2)
            d.check(not auto[id] and Light.value(id) == before, "Yes takes it off")
            d.pan(x, 1200, x, 864)
            d.check(panelShown() and Light.value(id) > before, "and the next slide sets it")
            d.wait(3.2)
        end
    end)

    -- Below the lowest: off, asked even when streamlined
    powerd:setIntensity(5)
    d.drag(1234, 500, 1234, 1400)
    d.wait(0.3)
    d.check(top().name == "pbui_question" and powerd:isFrontlightOn(), "past the lowest asks")
    d.shot("light-off")
    d.button(top(), 1)
    d.check(powerd:frontlightIntensity() == 1, "No leaves it at its lowest")
    d.drag(1234, 500, 1234, 1400)
    d.wait(0.3)
    d.button(top(), 2)
    d.check(not powerd:isFrontlightOn(), "Yes turns it off")
    d.pan(1234, 500, 1234, 900)
    d.check(not powerd:isFrontlightOn() and not panelShown(), "a slide down leaves it off")

    d.withPrompts(function()
        d.pan(1234, 1200, 1234, 864)
        d.check(top().name == "pbui_question" and powerd:isFrontlightOn(), "up lights it and asks")
        d.shot("light-on")
        d.button(top(), 1)
        d.check(not powerd:isFrontlightOn(), "No turns it off again")
        d.pan(1234, 1200, 1234, 864)
        d.button(top(), 2)
        d.check(powerd:isFrontlightOn(), "Yes leaves it on")
        d.pan(1234, 1200, 1234, 864)
        d.check(panelShown() and powerd:frontlightIntensity() > 1, "and the next slide sets it")
        d.wait(3.2)
        powerd:turnOffFrontlight()
    end)
    d.pan(1234, 1200, 1234, 864)
    d.check(powerd:isFrontlightOn() and panelShown(), "streamlined, up turns it on and sets it")

    -- The screen turning takes the panel away
    d.wait(0.2)
    ui.pbui.light_slide:close()
    d.check(not panelShown(), "closed with the reader")
end
