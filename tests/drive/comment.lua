-- The firmware's comment dialog: new, edited, deleted and cancelled comments on highlights
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Theme = require("pbui/base/theme")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function find(name)
        for _index, w in ipairs(UIManager._window_stack) do
            if w.widget.name == name then return w.widget end
        end
    end
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    local function count()
        return #ui.annotation.annotations
    end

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
    d.check(c and c.state == "Create", "the comment dialog, for a new comment")
    d.check(not c:canSave(), "SAVE grey with no text")
    d.shot("comment-new")
    -- The buttons show their press on touch; SAVE, grey, doesn't; × answers beyond its icon
    local function touchRel(rel, dx, away)
        local r = c:abs(rel)
        local tx, ty = r.x + r.w / 2 + (dx or 0), r.y + r.h / 2
        d.touch(tx, ty)
        local pressed = c.pressed
        -- Dragged off within the frame, not onto the keyboard
        d.drag(tx, ty, tx, ty + away)
        d.release(tx, ty + away)
        d.wait(0.5)
        return pressed
    end
    d.check(touchRel(c.left_rel, 0, -40) == "left", "CANCEL pressed on touch")
    local rp = touchRel(c.right_rel, 0, -40)
    d.check(rp == nil, "grey SAVE not pressed on touch: " .. tostring(rp))
    d.check(
        touchRel(c.close_rel, c.close_rel.w / 2 + Theme.dp(5), 40) == "close",
        "× pressed on touch just beside the icon"
    )
    d.check(find("pbui_comment_dialog") == c and c.pressed == nil, "touches let go, still open")
    -- ···: KOReader's extras; paste the highlighted text, then delete it all
    tapRel(c, c.more_rel)
    local menu = top()
    local _ = require("gettext")
    d.check(
        menu.name == "pbui_choice" and menu.choices[1].text == _("Paste highlighted text"),
        "··· menu: " .. tostring(menu.choices and menu.choices[1].text)
    )
    d.shot("comment-more")
    local item1 = menu:itemRect(1)
    d.tap(item1.x + 100, item1.y + item1.h / 2)
    d.wait(0.8)
    d.check(
        (c.input:getText() or "") == ui.highlight.selected_text.text,
        "the highlighted text pasted: " .. tostring(c.input:getText())
    )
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
    d.check(
        isz.h <= box.h and isz.w <= box.w,
        "the text stays in its box: " .. isz.w .. "x" .. isz.h .. " in " .. box.w .. "x" .. box.h
    )
    d.shot("comment-long")
    local tw = c.input.text_widget
    -- Scrolled to a last page only partly filled (two lines in sight): the bar at the
    -- bottom of the text, not past it (on the device, with a short note, it went below
    -- the box)
    local tb = tw.text_widget
    local was = tb.virtual_line_num
    tb.virtual_line_num = #tb.vertical_string_list - 1
    tb:_updateLayout()
    UIManager:setDirty("all", "ui")
    d.wait(0.5)
    local Screen = require("device").screen
    local track = c:barTrack()
    local function dark(px, py)
        return Screen.bb:getPixel(px, py):getColor8().a < 128
    end
    local below = 0
    -- The dp(13) gap under the box (in landscape the buttons' line comes right after it)
    for py = box.y + box.h, box.y + box.h + require("pbui/base/theme").dp(13) - 1 do
        for px = track.x, track.x + track.w - 1 do
            if dark(px, py) then below = below + 1 end
        end
    end
    local mid = track.x + math.floor(track.w / 2)
    d.check(
        below == 0 and dark(mid, track.y + track.h - 3),
        "a partly filled last page: the bar at the box's bottom, not past it ("
            .. below
            .. " dark pixels below)"
    )
    d.shot("comment-long-end")
    tb.virtual_line_num = was
    tb:_updateLayout()
    UIManager:setDirty("all", "ui")
    d.wait(0.5)
    -- A swipe down scrolls back up; the bar is drawn where KOReader refreshes its own
    local low = tw.text_widget:getVisibleHeightRatios()
    d.swipe(box.x + 200, box.y + 60, box.x + 200, box.y + box.h - 20)
    d.wait(0.8)
    tw = c.input.text_widget
    d.check(tw.text_widget:getVisibleHeightRatios() < low, "scrolled up by a swipe")
    -- The bar as the firmware's: dp(4.31) wide, dp(4.31) in from the box's right edge
    local bar_rows = 0
    for py = track.y, track.y + track.h - 1 do
        if dark(mid, py) then bar_rows = bar_rows + 1 end
    end
    local gap_clear = true
    for px = track.x + track.w, box.x + box.w - 2 do
        for py = track.y, track.y + track.h - 1 do
            if dark(px, py) then gap_clear = false end
        end
    end
    d.check(
        bar_rows >= Theme.dp(25) and gap_clear and track.x + 2 * track.w == box.x + box.w - 1,
        "the bar at the box's right edge: "
            .. bar_rows
            .. " rows, "
            .. (box.x + box.w - 1 - track.x - track.w)
            .. " px in"
    )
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
    d.check(
        top() ~= nil
            and top().name ~= "ClipboardDialog"
            and find("pbui_comment_dialog")
            and not (top().title and top().title == _("Clipboard")),
        "no clipboard menu: " .. tostring(top().name)
    )
    d.check(tw.text_widget:getVisibleHeightRatios() < low, "held then moved: scrolled up")
    -- Held still long enough: KOReader's clipboard menu, a moment later than it would
    local before_hold = top()
    d.press(box.x + 200, box.y + 60) -- the hold, and half a second
    d.check(top() == before_hold, "no clipboard menu yet")
    d.wait(0.6)
    d.check(
        top() ~= before_hold,
        "the clipboard menu, once held long enough: " .. tostring(top().name)
    )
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
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.note == "A fine line." then item = a end
    end
    d.check(item and item.color == "blue", "with its note, in blue")

    -- Its comment edited, from its popup (a long press). The press is where the word was
    -- chosen, which may be beside it (past the line's end): KOReader's snap to the word
    -- counts as a press on its highlight.
    d.hold(x, y)
    d.wait(0.8)
    d.check(top().name == "pbui_selection_popup", "its popup")
    d.check(top().existing == true, "the highlight's own popup, not a new selection")
    c = tapComment()
    d.check(c and c.state == "Edit" and c.input:getText() == "A fine line.", "the comment to edit")
    d.check(not c:canSave(), "SAVE grey until it's changed")
    d.shot("comment-edit")
    c.input:addChars(" Truly.")
    d.wait(0.3)
    tapRel(c, c.right_rel)
    d.check(item.note == "A fine line. Truly." and count() == before + 1, "edited")

    -- And deleted: the highlight stays
    d.hold(x, y)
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
