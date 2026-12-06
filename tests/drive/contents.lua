-- The Contents screen: from the menu's contents button, its tabs, going to a chapter.
return function(d)
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    d.tap(632, 840)
    d.wait(1)
    d.tap(170, 185) -- contents, in the menu's toolbar
    d.wait(1)
    local c = top()
    d.check(c.name == "pbui_contents", "contents open")
    d.shot("contents")
    local list = c.tabs[1].list
    d.check(#list.rows_cache > 0, "chapters listed: " .. #list.rows_cache)

    -- A drag scrolls it
    local before = list.scroll.offset
    d.drag(600, 1200, 600, 1400)
    d.release(600, 1400)
    d.wait(0.5)
    d.check(
        list.scroll.offset ~= before or list.scroll:max() == 0,
        "scrolled: " .. before .. " to " .. list.scroll.offset
    )

    -- Chapters with sections start closed, but for the current one's
    list.scroll.offset = 0
    c:redraw()
    d.wait(0.5)
    local entries = 0
    for _index in ipairs(d.reader().toc.toc) do
        entries = entries + 1
    end
    d.check(#list.rows_cache < entries, "some closed: " .. #list.rows_cache .. " of " .. entries)
    d.shot("contents-collapsed")
    d.check(
        list:buttonRect() ~= nil and select(2, list:buttonRect()) == "Expand all",
        "an Expand all button"
    )

    -- A closed chapter's ＋ opens it
    local closed
    for i, row in ipairs(list.rows_cache) do
        if row.has_children and not closed and list:rowRect(i).y < 1400 then
            local before_rows = #list.rows_cache
            closed = row
            local r = list:rowRect(i)
            d.tap(r.x + 100, r.y + 50)
            d.wait(1)
            d.check(
                #list.rows_cache ~= before_rows,
                "its ＋/− opened or closed it: " .. before_rows .. " to " .. #list.rows_cache
            )
            d.check(c.tabs[1] and top() == c, "still on the contents")
        end
    end
    d.check(closed ~= nil, "a chapter with sections in view")

    -- Expand all, then Collapse all
    local button = list:buttonRect()
    d.tap(button.x + 100, button.y + 50)
    d.wait(1)
    d.check(#list.rows_cache == entries, "all open: " .. #list.rows_cache)
    d.check(select(2, list:buttonRect()) == "Collapse all", "then a Collapse all button")
    d.shot("contents-expanded")
    d.tap(button.x + 100, button.y + 50)
    d.wait(1)
    local top_level = 0
    for _index, item in ipairs(d.reader().toc.toc) do
        if (item.depth or 1) == 1 then top_level = top_level + 1 end
    end
    d.check(
        #list.rows_cache == top_level,
        "all closed: " .. #list.rows_cache .. " top-level " .. top_level
    )

    -- Bookmarks: none yet
    d.tap(474, 300)
    d.wait(1)
    d.check(c.current == 2, "bookmarks tab")
    d.shot("contents-bookmarks-empty")

    -- Back to contents, and a chapter
    d.tap(158, 300)
    d.wait(1)
    list.scroll.offset = 0
    c:redraw()
    d.wait(0.5)
    local row = list.rows_cache[3]
    local r = list:rowRect(3)
    d.tap(400, r.y + 50)
    d.wait(1.5)
    d.check(top().name ~= "pbui_contents", "closed after choosing a chapter")
    d.check(
        d.reader():getCurrentPage() == row.page,
        "on the chapter's page: " .. d.reader():getCurrentPage() .. " vs " .. tostring(row.page)
    )

    -- A bookmark there, then it in the list
    d.reader():handleEvent(require("ui/event"):new("ToggleBookmark"))
    d.wait(0.5)
    d.tap(632, 840)
    d.wait(1)
    d.tap(170, 185)
    d.wait(1)
    c = top()
    d.tap(474, 300)
    d.wait(1)
    d.check(#c.tabs[2].list.rows_cache == 1, "the bookmark listed")
    d.shot("contents-bookmarks")
    d.reader():handleEvent(require("ui/event"):new("ToggleBookmark"))
    c:onClose()
    d.wait(0.5)
end
