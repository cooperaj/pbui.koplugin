-- The page-turn buttons follow KOReader's taps: swapped while reading goes right to left
-- (an RTL UI or an inverted reading order, not both), KOReader's own again on close
return function(d)
    local BD = require("ui/bidi")
    local Device = require("device")
    local Event = require("ui/event")
    local PageTurnKeys = require("pbui/reader/pageturnkeys")
    local ui = d.reader()

    if not Device:hasKeys() then
        d.check(true, "no buttons here: nothing to swap")
        return
    end
    -- A key that turns forward in KOReader's own map
    local fwd_key
    for key, value in pairs(Device.input.event_map) do
        if value == "LPgFwd" then
            fwd_key = key
            break
        end
    end
    d.check(fwd_key ~= nil, "the device has a forward button")
    local function forward()
        return Device.input.event_map[fwd_key] == "LPgFwd"
    end

    d.check(forward() and not PageTurnKeys.swapped, "left to right: KOReader's buttons")

    ui:handleEvent(Event:new("ToggleReadingOrder", true))
    d.check(
        ui.view.inverse_reading_order and not forward() and PageTurnKeys.swapped,
        "an inverted reading order swaps them"
    )
    ui:handleEvent(Event:new("ToggleReadingOrder", false))
    d.check(forward() and not PageTurnKeys.swapped, "and back again")

    -- An RTL UI, with and without the book's order inverted
    local mirrored = BD._mirrored_ui_layout
    BD._mirrored_ui_layout = true
    PageTurnKeys.install(ui)
    d.check(not forward(), "an RTL UI swaps them, as stock's Arabic does")
    ui:handleEvent(Event:new("ToggleReadingOrder", true))
    d.check(forward(), "an RTL UI with the order inverted reads left to right")
    ui:handleEvent(Event:new("ToggleReadingOrder", false))
    d.check(not forward(), "and right to left again")
    PageTurnKeys.restore()
    d.check(forward() and not PageTurnKeys.swapped, "closing gives KOReader's buttons back")
    BD._mirrored_ui_layout = mirrored
    PageTurnKeys.install(ui)
    d.check(forward(), "left to right once more")
end
