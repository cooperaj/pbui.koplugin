-- The firmware's comment dialog, from the selection popup's comment button: a new comment
-- saved with a colour as a highlight with its note; a highlight's comment edited, then
-- deleted (the highlight stays); CANCEL leaving nothing. SAVE waits for a change.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
    local function find(name)
        for _, w in ipairs(UIManager._window_stack) do
            if w.widget.name == name then return w.widget end
        end
    end
    local ui = setmetatable({}, { __index = function(_, k) return d.reader()[k] end })
    local function count() return #ui.annotation.annotations end

    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local before = count()
    local x, y = 400, 700

    local function tapComment()
        local p = top()
        local b = p.buttons[1]
        d.tap(p.panel.x + b.dx + b.size / 2, p.panel.y + b.dy + b.size / 2)
        d.wait(1)
        return find("pbui_comment_dialog")
    end
    local function tapRel(c, rel)
        local r = c:abs(rel)
        d.tap(r.x + r.w / 2, r.y + r.h / 2)
        d.wait(0.8)
    end

    -- A new comment
    d.hold(x, y)
    d.wait(0.5)
    local c = tapComment()
    d.check(c and not c.editing, "the comment dialog, for a new comment")
    d.check(not c:canSave(), "SAVE grey with no text")
    d.shot("comment-new")
    -- ···: KOReader's extras; paste the highlighted text, then delete it all
    tapRel(c, c.more_rel)
    local menu = top()
    local _ = require("gettext")
    d.check(menu.name == "pbui_choice" and menu.choices[1].text == _("Paste highlighted text"), "··· menu: " .. tostring(menu.choices and menu.choices[1].text))
    d.shot("comment-more")
    local item1 = menu:itemRect(1)
    d.tap(item1.x + 100, item1.y + item1.h / 2)
    d.wait(0.8)
    d.check((c.input:getText() or "") == ui.highlight.selected_text.text, "the highlighted text pasted: " .. tostring(c.input:getText()))
    tapRel(c, c.more_rel)
    menu = top()
    for i, ch in ipairs(menu.choices) do
        if ch.text == _("Delete all") then
            local r2 = menu:itemRect(i)
            d.tap(r2.x + 100, r2.y + r2.h / 2)
        end
    end
    d.wait(0.8)
    d.check((c.input:getText() or "") == "", "deleted all")
    -- Longer than the box: it scrolls inside it
    c.input:addChars(string.rep("A long comment that goes on and on. ", 30))
    d.wait(0.5)
    local isz = c.input:getSize()
    local box = c:abs(c.box_rel)
    d.check(isz.h <= box.h and isz.w <= box.w, "the text stays in its box: " .. isz.w .. "x" .. isz.h .. " in " .. box.w .. "x" .. box.h)
    d.shot("comment-long")
    -- A swipe down scrolls back up; the bar is drawn where KOReader refreshes its own
    local tw = c.input.text_widget
    local low = tw.text_widget:getVisibleHeightRatios()
    d.swipe(box.x + 200, box.y + 60, box.x + 200, box.y + box.h - 20)
    d.wait(0.8)
    tw = c.input.text_widget
    d.check(tw.text_widget:getVisibleHeightRatios() < low, "scrolled up by a swipe")
    d.check(tw.dimen.x + tw.dimen.w <= box.x + box.w, "the bar's column inside the box")
    d.shot("comment-long-scrolled")
    -- A slow drag scrolls it too, with the finger, wherever it's let go
    low = tw.text_widget:getVisibleHeightRatios()
    d.drag(box.x + 200, box.y + box.h - 60, box.x + 200, box.y - 100)
    d.release(box.x + 200, box.y - 100)
    d.wait(0.8)
    tw = c.input.text_widget
    d.check(tw.text_widget:getVisibleHeightRatios() > low, "scrolled down by a drag")
    -- Held a moment, then moved: a scroll, not the clipboard menu
    low = tw.text_widget:getVisibleHeightRatios()
    d.press(box.x + 200, box.y + 60)
    d.hold_move(box.x + 200, box.y + box.h - 20)
    d.lift(box.x + 200, box.y + box.h - 20)
    d.wait(1)
    tw = c.input.text_widget
    d.check(top() ~= nil and top().name ~= "ClipboardDialog" and find("pbui_comment_dialog") and
        not (top().title and top().title == _("Clipboard")), "no clipboard menu: " .. tostring(top().name))
    d.check(tw.text_widget:getVisibleHeightRatios() < low, "held then moved: scrolled up")
    -- Held still long enough: KOReader's clipboard menu, a moment later than it would
    local before_hold = top()
    d.press(box.x + 200, box.y + 60) -- the hold, and half a second
    d.check(top() == before_hold, "no clipboard menu yet")
    d.wait(0.6)
    d.check(top() ~= before_hold, "the clipboard menu, once held long enough: " .. tostring(top().name))
    UIManager:close(top())
    d.lift(box.x + 200, box.y + 60)
    d.wait(0.5)
    c.input:delAll()
    d.wait(0.3)
    c.input:addChars("A fine line.")
    d.wait(0.3)
    d.check(c:canSave(), "SAVE once there's text")
    tapRel(c, c.cells[1].rel)
    d.check(c.color == "blue", "blue chosen")
    d.shot("comment-typed")
    tapRel(c, c.right_rel)
    d.check(find("pbui_comment_dialog") == nil, "saved and closed")
    d.check(count() == before + 1, "a highlight added")
    local item
    for _, a in ipairs(ui.annotation.annotations) do
        if a.note == "A fine line." then item = a end
    end
    d.check(item and item.color == "blue", "with its note, in blue")

    -- Its comment edited
    d.tap(x, y)
    d.wait(0.8)
    d.check(top().name == "pbui_selection_popup", "its popup")
    c = tapComment()
    d.check(c and c.editing and c.input:getText() == "A fine line.", "the comment to edit")
    d.check(not c:canSave(), "SAVE grey until it's changed")
    d.shot("comment-edit")
    c.input:addChars(" Truly.")
    d.wait(0.3)
    tapRel(c, c.right_rel)
    d.check(item.note == "A fine line. Truly." and count() == before + 1, "edited")

    -- And deleted: the highlight stays
    d.tap(x, y)
    d.wait(0.8)
    c = tapComment()
    tapRel(c, c.left_rel)
    d.check(find("pbui_comment_dialog") == nil and item.note == nil, "comment deleted")
    d.check(count() == before + 1, "the highlight stays")
    for i, a in ipairs(ui.annotation.annotations) do
        if a == item then ui.highlight:deleteHighlight(i) end
    end
    d.wait(0.5)

    -- CANCEL: nothing saved
    d.hold(x, y)
    d.wait(0.5)
    c = tapComment()
    c.input:addChars("Never mind.")
    tapRel(c, c.left_rel)
    d.check(find("pbui_comment_dialog") == nil and count() == before, "cancelled, nothing added")
    d.check(ui.highlight.selected_text == nil, "the selection cleared")
end
