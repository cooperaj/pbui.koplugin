-- KOReader's settings, as the firmware's: from the panel's gear, through a page and back.
return function(d)
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    d.tap(632, 840)
    d.tap(632, 60)
    d.wait(0.5)
    local panel = top()
    d.tap(panel.header.settings.x + 50, panel.header.settings.y + 50)
    d.wait(0.5)
    local s = top()
    d.check(s.name == "pbui_settings", "the gear opened the settings")
    d.check(
        #s:page().visible >= 5,
        "a row for each of KOReader's menu tabs (" .. #s:page().visible .. ")"
    )
    d.check(s.status_bar.handle_icon == nil, "no panel handle in the settings' status bar")
    d.shot("settings")

    -- Into KOReader's Settings tab, then a page under it
    local rows = s:rowRects()
    local target
    for _index, r in ipairs(rows) do
        if r.item.text == "Settings" then target = r end
    end
    d.check(target ~= nil, "a Settings row")
    d.tap(400, target.rect.y + 50)
    d.wait(0.5)
    d.check(#s.pages == 2, "it opened a page")
    d.shot("settings-sub")
    local sub
    for _index, r in ipairs(s:rowRects()) do
        if (r.item.sub_item_table or r.item.sub_item_table_func) and not sub then sub = r end
    end
    d.tap(400, sub.rect.y + 50)
    d.wait(0.5)
    d.check(#s.pages == 3, "and a page under that")
    d.shot("settings-sub2")

    -- Scroll if it's long
    if s.page_buttons then
        d.tap(s.page_buttons.down.x + 40, s.page_buttons.down.y + 40)
        d.wait(0.5)
        d.check(s:page().offset > 0, "the down button scrolled")
        d.shot("settings-scrolled")
    end

    -- The breadcrumb's dots go back to the top
    d.tap(60, s.header_line_y + 40)
    d.wait(0.5)
    d.check(#s.pages == 1, "the breadcrumb went back to the top")

    -- The back chevron shows its press on touch
    d.touch(s.back_rect.x + 50, s.back_rect.y + 50)
    d.check(s.pressed == "back", "back pressed on touch")
    d.drag(s.back_rect.x + 50, s.back_rect.y + 50, 600, 1300)
    d.release(600, 1300)
    d.wait(0.5)
    d.check(s.pressed == nil and top().name == "pbui_settings", "let go, still open")

    -- And the back chevron to the book
    d.tap(s.back_rect.x + 50, s.back_rect.y + 50)
    d.wait(0.5)
    d.check(top().name ~= "pbui_settings", "back returned to the book")
end
