-- The firmware's search: the toolbar's search opens the bar above the keyboard; Enter goes
-- to the first match, with the stock box at the bottom right in place of KOReader's
-- results dialog; ▶ and ◀ go to the next and previous match, the magnifier opens the bar
-- again with the text, and a tap on the page leaves the search.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function find(name)
        for _index, w in ipairs(UIManager._window_stack) do
            if w.widget.name == name then return w.widget end
        end
    end
    local Screen = require("device").screen
    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local start = ui:getCurrentPage()

    -- The toolbar's search
    d.tap(632, 840)
    d.wait(1)
    local menu = top()
    local button
    for _index, b in ipairs(menu.top_buttons) do
        if b.id == "search" then button = b end
    end
    d.tap(button.rect.x + button.rect.w / 2, button.rect.y + button.rect.h / 2)
    d.wait(1)
    local bar = find("pbui_search_bar")
    d.check(bar ~= nil, "the search bar")
    d.check(
        bar.bar.y + bar.bar.h <= Screen:getHeight() - bar.input:getKeyboardDimen().h + 1,
        "above the keyboard"
    )
    d.shot("search-bar")

    -- Enter: the first match, and the box in place of KOReader's dialog
    bar.input:addChars("Romeo")
    bar.input:addChars("\n")
    d.wait(1.5)
    local box = find("pbui_search_box")
    d.check(box ~= nil and find("pbui_search_bar") == nil, "the results' box")
    local shown_dialog = false
    for _index, w in ipairs(UIManager._window_stack) do
        if w.widget == ui.search.search_dialog then shown_dialog = true end
    end
    d.check(not shown_dialog, "KOReader's results dialog kept away")
    local m = ui.pbui.state.search
    d.check(m and m.current and #m.results > 1, "the matches found: " .. tostring(m and #m.results))
    local first = ui:getCurrentPage()
    d.check(first >= start, "at the first match on the page or after: page " .. first)
    -- The match shown, white on black: mostly dark where it is
    local function inverted()
        local item = m.results[m.current]
        local boxes = ui.document:getScreenBoxesFromPositions(item.start, item["end"], true)
        local b = boxes[1]
        local dark, n = 0, 0
        for x = b.x + 2, b.x + b.w - 3, 3 do
            for y = b.y + 2, b.y + b.h - 3, 3 do
                n = n + 1
                if Screen.bb:getPixel(x, y):getColor8().a < 128 then dark = dark + 1 end
            end
        end
        return n > 0 and dark / n > 0.5
    end
    d.check(inverted(), "the match white on black")
    d.shot("search-results")

    local function tapCell(i)
        local r = box.cells[i].rect
        d.tap(r.x + r.w / 2, r.y + r.h / 2)
        d.wait(1)
    end
    -- Shown pressed as the finger comes down; a cell's pixels in, the next one out
    local r3 = box.cells[3].rect
    d.touch(r3.x + r3.w / 2, r3.y + r3.h / 2)
    d.check(box.pressed == box.cells[3], "a cell pressed on touch")
    local Geom = require("ui/geometry")
    local function cellAt(x, y)
        local t = box:targetAt(Geom:new { x = x, y = y, w = 0, h = 0 })
        return t and t.id
    end
    d.check(
        cellAt(r3.x + r3.w - 1, r3.y + 5) == box.cells[3]
            and cellAt(r3.x + r3.w, r3.y + 5) ~= box.cells[3],
        "a cell's last pixel in, the one after not"
    )
    -- ▶ and ◀: one match at a time
    local index = m.current
    tapCell(3)
    d.check(m.current == index + 1 and inverted(), "▶: the next match, " .. m.current)
    tapCell(3)
    tapCell(1)
    d.check(m.current == index + 1, "◀: back one, " .. m.current)
    d.check(find("pbui_search_box") == box, "the box stays")
    d.shot("search-next")

    -- The magnifier: the bar again, with the text
    tapCell(2)
    bar = find("pbui_search_bar")
    d.check(
        bar and bar.input:getText() == "Romeo" and find("pbui_search_box") == nil,
        "the bar again, with the text"
    )
    bar:onClose()
    d.wait(0.5)

    -- From the bar again, then a tap on the page leaves the search
    require("pbui/reader/search").find(ui, "Juliet")
    d.wait(1.5)
    box = find("pbui_search_box")
    d.check(box ~= nil, "searching again")
    d.tap(300, 300)
    d.wait(0.8)
    d.check(find("pbui_search_box") == nil and top() == ui, "a tap on the page leaves the search")
    d.check(ui.pbui.state.search == nil, "the match no longer marked")

    -- Nothing found: the firmware's notice (capture `search-no-results-stock`), in KOReader's
    -- words, gone by itself
    require("pbui/reader/search").find(ui, "zzqxzzqx")
    d.wait(1)
    local notice = find("pbui_notice")
    d.check(
        notice ~= nil
            and notice.text == require("gettext")("No results in the document")
            and find("pbui_search_box") == nil,
        "nothing found: the notice"
    )
    d.shot("search-no-results")
    d.wait(3.2)
    d.check(find("pbui_notice") == nil, "the notice gone by itself")
end
