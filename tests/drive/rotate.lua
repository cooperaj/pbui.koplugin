-- The Rotate sheet: open it from the menu, turn the screen with a tile, turn it back from
-- the sheet as laid out again for the new shape, its icons turned with the screen.
return function(d)
    local Options = require("pbui/base/options")
    local ui = d.reader()

    d.tap(632, 840)
    d.wait(1)
    d.tap(492, 1320) -- Rotate
    d.wait(1)
    d.shot("rotate")
    local sheet = ui.pbui.sheet
    d.check(sheet ~= nil, "rotate sheet open")

    local function tap(rect)
        d.tap(rect.x + math.floor(rect.w / 2), rect.y + math.floor(rect.h / 2))
    end
    local t2 = sheet.tabs[1].tiles[2].rect
    d.touch(t2.x + math.floor(t2.w / 2), t2.y + math.floor(t2.h / 2))
    d.check(
        sheet.tabs[1].chosen == 3,
        "the tile pressed on touch: " .. tostring(sheet.tabs[1].chosen)
    )
    tap(sheet.tabs[1].tiles[2].rect)
    d.wait(2)
    d.check(Options.rotation() == 3, "turned: " .. Options.rotation())
    d.check(ui.pbui.sheet == sheet, "sheet still open")
    local r = sheet.tabs[1].tiles[1].rect
    d.check(r.w > r.h, "tiles turned with the screen: " .. r.w .. "x" .. r.h)
    d.shot("rotate-landscape")

    tap(sheet.tabs[1].tiles[1].rect)
    d.wait(2)
    d.check(Options.rotation() == 0, "upright again: " .. Options.rotation())
    d.shot("rotate-back")

    d.tap(632, 400)
    d.wait(1)
    d.check(ui.pbui.sheet == nil, "closed")
end
