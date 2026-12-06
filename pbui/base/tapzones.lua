--[[--
KOReader's tap zones, by id, as sets the plugin's own zones override.

A zone's `overrides` names the zones it takes a tap from where they overlap. Several of
the plugin's zones override much the same ones, so each set is named here once and a zone
lists "these, plus that" (`ids`).
]]

local TapZones = {}

--- Joins lists of zone ids, and single ids, into one list.
function TapZones.ids(...)
    local joined = {}
    for _index, part in ipairs { ... } do
        if type(part) == "table" then
            for _index, id in ipairs(part) do
                table.insert(joined, id)
            end
        else
            table.insert(joined, part)
        end
    end
    return joined
end

-- The taps that turn the page, forward and back
TapZones.PAGE_TURNS = { "tap_forward", "tap_backward" }

-- KOReader's config menu, from the bottom of the page (and its extended zone)
TapZones.CONFIG_MENUS = { "readerconfigmenu_tap", "readerconfigmenu_ext_tap" }

-- What a tap on the page itself can mean besides turning it: a highlight, a link, the
-- menu, the status bar, KOReader's footer
TapZones.PAGE_CONTENT = {
    "readerhighlight_tap",
    "tap_link",
    "readermenu_tap",
    "pbui_status_bar_tap",
    "readerfooter_tap",
}

-- All the reader's taps on the page: its content and page turns, and the corner at the
-- bottom left
TapZones.READER_TAPS =
    TapZones.ids(TapZones.PAGE_CONTENT, TapZones.PAGE_TURNS, "tap_left_bottom_corner")

return TapZones
