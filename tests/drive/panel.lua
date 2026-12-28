-- The system panel: open it from the menu's status bar handle, use its controls, close it.
return function(d)
    local Device = require("device")
    local Geom = require("ui/geometry")
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local powerd = Device:getPowerDevice()
    local Light = require("pbui/device/light")

    -- Coordinates are at the captures' size, 1264x1680 (the default).
    d.tap(632, 840)
    d.check(top().name == "pbui_menu", "the menu opened")
    d.tap(632, 60) -- the handle in the status bar
    d.wait(0.5)
    local panel = top()
    d.check(panel.name == "pbui_panel", "the panel opened")
    d.shot("panel")

    -- DARKmode toggles KOReader's night mode
    local night = G_reader_settings:isTrue("night_mode")
    for _index, c in ipairs(panel.shortcut_cells) do
        if c.shortcut.id == "night_mode" then d.tap(c.icon.x + 50, c.icon.y + 50) end
    end
    d.wait(0.5)
    d.check(G_reader_settings:isTrue("night_mode") ~= night, "DARKmode toggled night mode")
    for _index, c in ipairs(panel.shortcut_cells) do
        if c.shortcut.id == "night_mode" then d.tap(c.icon.x + 50, c.icon.y + 50) end
    end
    d.wait(0.5)
    d.check(G_reader_settings:isTrue("night_mode") == night, "and back")

    -- What's beneath stays faded through all that, and only once: faded black is mid-grey
    local Screen = Device.screen
    d.wait(0.3)
    local darkest = 255
    for x = 0, Screen:getWidth() - 1, 3 do
        for y = panel.rect.h + 5, Screen:getHeight() - 1, 7 do
            local v = Screen.bb:getPixel(x, y):getColor8().a
            if v < darkest then darkest = v end
        end
    end
    d.check(
        darkest >= 120 and darkest <= 135,
        "beneath is faded once (darkest grey " .. darkest .. ")"
    )

    if panel.has_frontlight then
        -- The switch turns the light off and on
        if not powerd:isFrontlightOn() then
            d.tap(1100, 450)
            d.wait(0.5)
        end
        d.check(powerd:isFrontlightOn(), "the light is on")
        local c = panel.controls[1]
        local x0, x1 = c.slider:ends()
        local y = c.slider.rect.y + c.slider.rect.h / 2
        local lo, hi = Light.range(c.id)
        local function near(v, f, what)
            d.check(
                math.abs(v - (lo + f * (hi - lo))) <= (hi - lo) * 0.03,
                what .. ": brightness " .. v .. ", expected about " .. (lo + f * (hi - lo))
            )
        end

        -- Dragging the brightness slider changes the light as it goes, and where it's let go
        d.drag(x0 + (x1 - x0) * 0.2, y, x0 + (x1 - x0) * 0.6, y)
        d.wait(0.2)
        near(powerd:frontlightIntensity(), 0.6, "while dragging")
        d.release(x0 + (x1 - x0) * 0.7, y)
        near(powerd:frontlightIntensity(), 0.7, "let go")
        d.shot("panel-brightness")

        -- Minus and plus step it
        local before = powerd:frontlightIntensity()
        d.tap(c.plus.x + 50, c.plus.y + 50)
        d.wait(0.3)
        d.check(powerd:frontlightIntensity() > before, "plus brightens")
        d.tap(c.minus.x + 50, c.minus.y + 50)
        d.wait(0.3)
        d.check(powerd:frontlightIntensity() == before, "minus dims it back")

        -- Touch and tap read the same targets: touched, plus shows pressed, and tapped it runs
        -- once; the slider takes a tap in its padding, where the bar isn't
        before = powerd:frontlightIntensity()
        d.touch(c.plus.x + 50, c.plus.y + 50)
        d.check(
            panel.pressed == "brightness_plus",
            "plus pressed on touch: " .. tostring(panel.pressed)
        )
        d.tap(c.plus.x + 50, c.plus.y + 50)
        d.wait(0.3)
        d.check(
            panel.pressed == nil and powerd:frontlightIntensity() > before,
            "and tapped, it brightened"
        )
        d.tap(c.minus.x + 50, c.minus.y + 50)
        d.wait(0.3)
        local hit = c.slider_hit
        d.check(
            panel:sliderAt(Geom:new { x = hit.x + 1, y = hit.y + 1, w = 0, h = 0 }) == c
                and panel:sliderAt(Geom:new { x = hit.x + hit.w, y = hit.y + 1, w = 0, h = 0 })
                    == nil,
            "the slider's hit area is padded once, at layout"
        )
        d.tap(hit.x + 1, hit.y + 1)
        d.wait(0.3)
        near(powerd:frontlightIntensity(), 0, "a tap on the padding, left of the bar")
        d.tap(x0 + (x1 - x0) * 0.7, y)
        d.wait(0.3)

        d.tap(1100, 450)
        d.wait(0.5)
        d.check(not powerd:isFrontlightOn(), "the switch turned the light off")
        d.shot("panel-light-off")
        d.check(
            math.abs(c.slider:xAt(Light.fraction(c.id)) - c.slider:xAt(0)) > 10,
            "the brightness still shows its level while the light's off"
        )
        local off = powerd:frontlightIntensity()
        d.tap(c.plus.x + 50, c.plus.y + 50)
        d.wait(0.3)
        d.check(
            not powerd:isFrontlightOn() and powerd:frontlightIntensity() == off,
            "plus does nothing while it's off"
        )
        d.tap(1100, 450)
        d.wait(0.5)
        d.check(powerd:isFrontlightOn(), "and on again")

        -- Dragging all the way down dims it, but leaves it on and adjustable
        d.pan(x0 + (x1 - x0) * 0.5, y, x0 - 50, y)
        d.check(
            powerd:isFrontlightOn(),
            "the slider's far left leaves the light on (" .. powerd:frontlightIntensity() .. ")"
        )
        d.tap(c.plus.x + 50, c.plus.y + 50)
        d.wait(0.3)
        d.check(powerd:frontlightIntensity() > lo + 1, "and plus still works")

        -- And at KOReader's lowest brightness (from its own settings), the switch turns it on
        powerd:setIntensity(lo)
        d.wait(0.3)
        d.check(not powerd:isFrontlightOn(), "KOReader's lowest brightness turns it off")
        d.tap(1100, 450)
        d.wait(0.5)
        d.check(powerd:isFrontlightOn(), "the switch turns it back on from there")

        -- Off a PocketBook, brightness has no Auto box, and warmth's is KOReader's auto warmth
        d.check(not c.auto, "brightness has no Auto box here")
        local w = panel.controls[2]
        local aw = panel.ui.autowarmth
        if w and aw then
            -- Put back as found at the end: left on, auto warmth sets night mode by the
            -- sun's times in every later run (systemnight.lua's checks)
            local was_mode, was_control = aw.activate, aw.control_warmth
            d.check(w.auto ~= nil, "warmth has an Auto box")
            if aw.activate ~= 0 and aw.control_warmth then
                d.tap(w.auto.box.x + w.auto.box.w / 2, w.auto.box.y + w.auto.box.h / 2)
                d.wait(0.5)
            end
            d.check(aw.activate == 0 or not aw.control_warmth, "auto warmth is off to begin")
            d.check(panel:controlEnabled(w), "and the warmth slider works")
            d.tap(w.auto.text.x + w.auto.text.w / 2, w.auto.text.y + w.auto.text.h / 2)
            d.wait(0.5)
            d.check(
                aw.activate ~= 0 and aw.control_warmth,
                "Auto turned auto warmth on (mode " .. aw.activate .. ")"
            )
            d.check(not panel:controlEnabled(w), "and greyed the warmth slider")
            d.shot("panel-auto")
            local warmth = powerd:frontlightWarmth()
            d.tap(w.plus.x + 50, w.plus.y + 50)
            d.wait(0.3)
            d.check(powerd:frontlightWarmth() == warmth, "plus does nothing while it's on")
            local mode = aw.activate
            d.tap(w.auto.box.x + w.auto.box.w / 2, w.auto.box.y + w.auto.box.h / 2)
            d.wait(0.5)
            d.check(aw.activate == 0 or not aw.control_warmth, "and Auto turned it off")
            d.check(panel:controlEnabled(w), "the warmth slider works again")
            d.tap(w.auto.box.x + w.auto.box.w / 2, w.auto.box.y + w.auto.box.h / 2)
            d.wait(0.5)
            d.check(aw.activate == mode, "on again, in the mode it had")
            d.tap(w.auto.box.x + w.auto.box.w / 2, w.auto.box.y + w.auto.box.h / 2)
            d.wait(0.5)
            aw.control_warmth = was_control
            G_reader_settings:saveSetting("autowarmth_control_warmth", was_control)
            aw:onAutoWarmthMode(was_mode)
            d.wait(0.5)
            d.check(aw.activate == was_mode, "auto warmth as it was found")
        end
    end

    -- The handle at the bottom closes it, back to the menu
    d.tap(632, panel.footer.rect.y + 60)
    d.wait(0.5)
    d.check(top().name == "pbui_menu", "the handle closed the panel")
    d.tap(632, 60)
    d.wait(0.5)
    d.tap(632, 1400) -- the faded menu beneath
    d.check(top().name == "pbui_menu", "tapping beneath closed it too")
end
