-- A settings page too long for the screen: page buttons scroll it a screenful at a time,
-- and it follows the finger, as the plugin's other lists do; a page keeps its place.
return function(d)
    local UIManager = require("ui/uimanager")
    local SettingsScreen = require("pbui/reader/settingsscreen")
    local s = SettingsScreen:new { ui = d.reader() }
    s:show()
    d.wait(0.5)
    -- Find a tab whose page doesn't fit
    local found
    for i = 1, #s:page().visible do
        local item = s:page().visible[i]
        if item.sub_item_table then
            s:openPage(item)
            d.wait(0.3)
            if s.page_buttons then
                found = item.text
                break
            end
            s:goToLevel(1)
            d.wait(0.3)
        end
    end
    d.check(found ~= nil, "a long page: " .. tostring(found))
    d.shot("settings-long")
    local b = s.page_buttons
    d.tap(b.down.x + 40, b.down.y + 40)
    d.wait(0.5)
    local offset = s:page().offset
    d.check(offset > 0, "down scrolled, to " .. offset)
    d.shot("settings-long-down")
    d.tap(b.up.x + 40, b.up.y + 40)
    d.wait(0.5)
    d.check(s:page().offset == 0, "up scrolled back")

    -- With the finger: dragged, then flicked (as far as the page goes)
    local max = s.scroll:max()
    d.drag(600, 1400, 600, 1300)
    d.wait(0.5)
    d.check(s.scroll.offset == math.min(max, 100), "follows the finger: " .. s.scroll.offset)
    d.release(600, 1300)
    d.wait(0.5)
    local let_go = s:page().offset
    d.check(let_go == math.min(max, 100), "let go where it was: " .. let_go)
    d.shot("settings-long-dragged")
    d.swipe(600, 1300, 600, 1250)
    d.wait(0.5)
    local flicked = s:page().offset
    d.check(flicked == math.min(max, let_go + 100), "flicked on: " .. flicked)

    -- The pixel's gap under the crumbs stays white: rows scrolled up past it once left
    -- their marks there
    local Screen = require("device").screen
    local gap_y = s.header_line_y + s.crumb_h + 1
    local marks = 0
    for x = 0, Screen:getWidth() - 1 do
        if Screen.bb:getPixel(x, gap_y):getColor8().a ~= 0xFF then marks = marks + 1 end
    end
    d.check(marks == 0, "nothing left under the crumbs' line (" .. marks .. " pixels)")

    -- At the end, the last row clear of the page buttons
    s.scroll:scrollTo(s.scroll:max(), "ui")
    d.wait(0.5)
    local rows = s:rowRects()
    local last = rows[#rows].rect
    d.check(
        last.y + last.h <= s.page_buttons.down.y,
        "the last row clear of the buttons: ends "
            .. (last.y + last.h)
            .. ", buttons at "
            .. s.page_buttons.down.y
    )
    d.shot("settings-long-end")
    s.scroll:scrollTo(flicked, "ui")
    d.wait(0.5)

    -- Into a page under it and back: still where it was
    local row
    for _index, r in ipairs(s:rowRects()) do
        if
            (r.item.sub_item_table or r.item.sub_item_table_func)
            and r.rect.y > s:listArea().y
            and not row
        then
            row = r
        end
    end
    if row then
        s:openPage(row.item)
        d.wait(0.3)
        d.check(s.scroll.offset == 0, "a new page starts at the top")
        s:goToLevel(#s.pages - 1)
        d.wait(0.3)
        d.check(s.scroll.offset == flicked, "back where it was: " .. s.scroll.offset)
    end
    UIManager:close(s)
end
