-- The Contents screen's Bookmarks tab, its long press (contents.lua, rowlist.lua): the row's
-- frame, then Open | Rename | Delete beside it; Rename's input bar with "Bookmark" all
-- selected, the name kept as KOReader's edited text and shown on the row; Open goes there;
-- Delete takes it out at once, the page's flag with it.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local _ = require("gettext")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function find(name)
        for i = #UIManager._window_stack, 1, -1 do
            local w = UIManager._window_stack[i].widget
            if w.name == name then return w end
        end
    end
    local ui = d.reader()
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
    -- Two bookmarks: pages 10 and 30
    for _index, page in ipairs { 10, 30 } do
        ui:handleEvent(Event:new("GotoPage", page))
        d.wait(0.5)
        ui.bookmark:toggleBookmark()
        d.wait(0.3)
    end
    ui:handleEvent(Event:new("GotoPage", 50))
    d.wait(0.5)

    ui.pbui:showContents("bookmarks")
    d.wait(1)
    local c = top()
    local list = c.tabs[2].list
    d.check(#list.rows_cache == 2, "two bookmarks")
    local function holdRow(i)
        local r = list:rowRect(i)
        d.hold(600, r.y + r.h / 2)
        d.wait(1)
        return top()
    end

    -- The long press: Open | Rename | Delete, text alone
    local menu = holdRow(1)
    local texts = {}
    for _i, ch in ipairs(menu.choices or {}) do
        table.insert(texts, ch.text)
    end
    d.check(
        menu.name == "pbui_choice"
            and menu.plain
            and table.concat(texts, "|") == "Open|Rename|Delete",
        "its menu: " .. table.concat(texts, "|")
    )
    d.check(list.pressed and list.pressed.i == 1, "the row framed while its menu shows")
    d.shot("bookmarks-hold")

    -- Rename: the bar with "Bookmark", all selected; typed, the row shows it
    menu:choose(2)
    d.wait(1)
    d.check(list.pressed == nil, "and not once it's chosen")
    local bar = find("pbui_input_bar")
    d.check(
        bar and bar.selected and bar.input:getText() == _("Bookmark"),
        "Rename: Bookmark, all selected"
    )
    d.shot("bookmarks-rename")
    bar.input:addChars("Act I")
    bar:enter()
    d.wait(1)
    local item = list.rows_cache[1].item
    d.check(item.text == "Act I" and item.text_edited, "kept as KOReader's edited text")
    d.shot("bookmarks-renamed")

    -- Open: to its page
    menu = holdRow(1)
    menu:choose(1)
    d.wait(1.5)
    d.check(
        ui.document:getCurrentPage() == 10,
        "Open: on its page: " .. ui.document:getCurrentPage()
    )
    d.check(top() ~= c, "the Contents screen closed")

    -- Delete: at once, the page's flag gone
    ui.pbui:showContents("bookmarks")
    d.wait(1)
    c = top()
    list = c.tabs[2].list
    d.check(ui.bookmark:isPageBookmarked(), "the page bookmarked")
    menu = holdRow(1)
    menu:choose(3)
    d.wait(1)
    d.check(#list.rows_cache == 1 and top() == c, "Delete: gone at once, nothing asked")
    d.check(not ui.bookmark:isPageBookmarked(), "the page's flag with it")
    d.shot("bookmarks-one")
    -- The menu as narrow as its text, as the firmware's (`bookmarks-tab-hold`: 147.6 dp wide)
    menu = holdRow(1)
    local mw = menu.popup.w / require("pbui/base/theme").dp_scale
    d.check(math.abs(mw - 147.6) < 8, ("its width: %.1f dp"):format(mw))
    local sw = require("device").screen:getWidth()
    d.check(math.abs(menu.popup.x - sw / 2) <= 1, "from the screen's middle: " .. menu.popup.x)
    menu:choose(3)
    d.wait(1)
    d.check(#list.rows_cache == 0, "none left")
    d.shot("bookmarks-empty")
    c:onClose()
    d.wait(0.5)
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
end
