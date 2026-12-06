-- The Contents screen's book info tab: the book's details, the heart, scrolling.
return function(d)
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    d.reader().pbui:showContents("info")
    d.wait(1.5)
    local c = top()
    d.check(c.name == "pbui_contents" and c.current == 4, "book info open")
    local info = c.tabs[4].list
    d.check(
        info.d.title == "Romeo and Juliet",
        "the title from the metadata: " .. tostring(info.d.title)
    )
    -- Refreshed dithered while the cover shows (InkView's colour boost on colour devices)
    d.check(
        c.dithered == (info:coverImage() ~= nil),
        "dithered with a cover: " .. tostring(c.dithered)
    )
    d.shot("bookinfo")

    -- In night mode the cover keeps its own colours, as KOReader's pictures do: on the
    -- screen, whose flag inverts what's drawn, its raw pixels are the cover's own
    local cover = info:coverImage()
    if cover then
        local Event = require("ui/event")
        local Screen = require("device").screen
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        d.wait(1)
        local b, cv = info.body, info.cover
        local x0 = b.x + cv.x + math.floor((cv.w - cover:getWidth()) / 2)
        local y0 = b.y - info.scroll.offset + cv.y
        local inv = Screen.bb:getInverse()
        -- Points across the cover clearly light or dark (mid-grey looks the same inverted)
        local checked, wrong = 0, 0
        Screen.bb:setInverse(0)
        for i = 1, 9 do
            for j = 1, 9 do
                local x, y =
                    math.floor(cover:getWidth() * i / 10), math.floor(cover:getHeight() * j / 10)
                local own = cover:getPixel(x, y):getColor8().a
                if math.abs(own - 128) > 40 then
                    checked = checked + 1
                    if math.abs(Screen.bb:getPixel(x0 + x, y0 + y):getColor8().a - own) > 1 then
                        wrong = wrong + 1
                    end
                end
            end
        end
        Screen.bb:setInverse(inv)
        d.check(
            inv == 1 and checked > 0 and wrong == 0,
            ("night mode: the cover's own colours (%d of %d points wrong)"):format(wrong, checked)
        )
        d.shot("bookinfo-night")
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        d.wait(1)
    end

    -- The heart: a favourite, then not
    local was = info:isFavorite()
    local h = info.heart_rect
    d.tap(h.x + h.w / 2, h.y + h.h / 2)
    d.wait(0.5)
    d.check(info:isFavorite() == not was, "heart toggled")
    d.shot("bookinfo-favorite")
    d.tap(h.x + h.w / 2, h.y + h.h / 2)
    d.wait(0.5)
    d.check(info:isFavorite() == was, "and back")

    -- Scrolls, if it's long
    if info.scroll:max() > 0 then
        d.drag(600, 1400, 600, 1100)
        d.release(600, 1100)
        d.wait(0.5)
        d.check(info.scroll.offset > 0, "scrolled: " .. info.scroll.offset)
        d.shot("bookinfo-scrolled")
    end
    -- CHOOSE ACTION: a menu with Add to Collection, which opens KOReader's collections
    local b = info.button
    d.tap(b.x + b.w / 2, b.y + 50)
    d.wait(1)
    d.check(top().name == "pbui_choice", "the action menu")
    d.shot("bookinfo-action")
    local item = top():itemRect(1)
    d.tap(item.x + 100, item.y + item.h / 2)
    d.wait(1.5)
    d.check(
        top() ~= c and top().name ~= "pbui_choice",
        "KOReader's collections open: " .. tostring(top().name or top().title)
    )
    d.shot("bookinfo-collections")
    UIManager:close(top())
    d.wait(0.5)
    c:onClose()
    d.wait(0.5)
end
