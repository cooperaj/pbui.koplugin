-- KOReader's night mode kept as the PocketBook's dark mode (systemnight.lua), with a
-- stand-in for the firmware's functions: taken from the system when it differs, without
-- auto warmth's dialog; each change in KOReader (its toggle, or a direct onSetNightMode as
-- auto warmth's schedule makes) sets the system's; waking takes it again.
return function(d)
    local UIManager = require("ui/uimanager")
    local Event = require("ui/event")
    local SystemNight = require("pbui/device/systemnight")
    local DeviceListener = require("device/devicelistener")
    local ui = d.reader()
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function night()
        return G_reader_settings:isTrue("night_mode")
    end
    local dark, sets = 1, 0
    SystemNight.stand_in = {
        hw_is_screen_mode_inverted = function()
            return dark
        end,
        hw_set_screen_mode_inverted = function(v)
            dark = v
            sets = sets + 1
        end,
    }
    local was = night()
    if was then
        ui.devicelistener:onSetNightMode(false)
        d.wait(0.5)
    end

    -- The system dark, KOReader light: KOReader follows, without a dialog
    SystemNight.install(ui)
    d.wait(1)
    d.check(
        night() and top() == ui,
        "night mode on, as the system, no dialog: " .. tostring(top().name)
    )
    d.check(sets == 0, "the system left as it was")

    -- Toggled in KOReader: the system follows
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    d.check(not night() and dark == 0 and sets == 1, "off in KOReader, off in the system")
    -- As auto warmth's schedule sets it, straight through the listener
    DeviceListener.onSetNightMode(ui.devicelistener, true)
    d.wait(0.5)
    d.check(night() and dark == 1, "auto warmth's change too")

    -- Changed in the system while asleep: taken on waking
    dark = 0
    UIManager:broadcastEvent(Event:new("Resume"))
    d.wait(1)
    d.check(not night(), "taken from the system on waking")

    -- While the system's panel is open (watch): a change there taken at once, not only on
    -- coming back
    d.check(not night(), "light before the panel")
    SystemNight.watch(ui)
    dark = 1
    d.wait(1)
    d.check(night(), "dark mode taken while the panel's open")
    UIManager:broadcastEvent(Event:new("Resume"))
    d.wait(0.5)
    dark = 0
    d.wait(1)
    d.check(night(), "no longer watched once KOReader's back")

    SystemNight.stand_in = nil
    if night() ~= was then ui.devicelistener:onSetNightMode(was) end
    d.wait(0.5)
end
