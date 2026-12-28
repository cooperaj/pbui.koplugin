--[[--
KOReader's tap zones, by id, as sets the plugin's own zones override: a zone's `overrides`
names the zones it takes a tap from; each shared set is named here once (`ids`).
Detail: SilverBullet Projects/pbui/Structure (Base helpers)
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

-- All that a drag on the page, its end or a quick one can mean: scrolling, turning the
-- page, the menus, KOReader's edge gestures
TapZones.DRAGS = {
    "rolling_pan",
    "rolling_pan_release",
    "rolling_swipe",
    "paging_pan",
    "paging_pan_release",
    "paging_swipe",
    "readermenu_pan",
    "readermenu_ext_pan",
    "readermenu_swipe",
    "readermenu_ext_swipe",
    "readerconfigmenu_pan",
    "readerconfigmenu_ext_pan",
    "readerconfigmenu_swipe",
    "readerconfigmenu_ext_swipe",
    "one_finger_swipe_left_edge_up",
    "one_finger_swipe_left_edge_down",
    "one_finger_swipe_right_edge_up",
    "one_finger_swipe_right_edge_down",
    "short_diagonal_swipe",
    "multiswipe",
}

return TapZones
