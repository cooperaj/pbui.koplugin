-- Selecting text: a long press on a word opens the selection popup, a colour highlights it,
-- a long press on the highlight opens it with a bin, recolouring and deleting it; a
-- dragged selection, ··· to KOReader's menu, and a tap elsewhere closing it.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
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

    -- While the long press is held: the word marked with the bar and handles, no grey fill
    d.press(x, y)
    d.check(
        ui.highlight.selected_text ~= nil and top() == d.reader(),
        "a word selected, no popup yet"
    )
    d.shot("selection-holding")
    d.hold_move(x + 250, y)
    d.check(
        #ui.highlight.selected_text.text > 0,
        "dragged out while held: " .. ui.highlight.selected_text.text
    )
    d.shot("selection-holding-pan")
    d.lift(x + 250, y)
    d.wait(0.5)
    d.check(top().name == "pbui_selection_popup", "the popup once let go")
    top():dismiss()
    d.wait(0.5)

    -- A word
    d.hold(x, y)
    d.wait(0.5)
    local p = top()
    d.check(p.name == "pbui_selection_popup", "the popup for a word: " .. tostring(p.name))
    d.check(not p.existing and p.trash == nil, "no bin for a new selection")
    d.check(ui.highlight.selected_text ~= nil, "the word selected")
    d.check(#ui.highlight.selected_text.text > 0, "selected: " .. ui.highlight.selected_text.text)
    d.shot("selection")
    local b, e = p.begin.rect, p["end"].rect
    d.check(b.x + b.w <= e.x + 1 and b.y == e.y, "handles at each end")
    d.check(p.panel.y + p.panel.h <= b.y, "the panel above the selection")

    -- Dragging the end handle on two words: the selection follows, the panel comes back
    local word = ui.highlight.selected_text.text
    local ex, ey = e.x + e.w / 2, e.y + e.h / 2
    d.drag(ex, ey, ex + 200, ey)
    d.check(p.drag ~= nil, "end handle picked up")
    d.check(
        #ui.highlight.selected_text.text > #word,
        "selection follows: " .. ui.highlight.selected_text.text
    )
    d.shot("selection-dragging")
    d.release(ex + 200, ey)
    d.wait(0.5)
    d.check(p.drag == nil and top() == p, "let go, the popup back")
    local longer = ui.highlight.selected_text.text
    d.check(p["end"].rect.x > e.x + 100, "the end handle at the new end")
    d.shot("selection-dragged")
    -- And the beginning handle back over the first word
    b = p.begin.rect
    local bx2, by2 = b.x + b.w / 2, b.y + b.h / 2
    local first_w = p.boxes[1].w
    d.drag(bx2, by2, bx2 + math.floor(first_w * 0.7), by2)
    d.release(bx2 + math.floor(first_w * 0.7), by2)
    d.wait(0.5)
    d.check(
        #ui.highlight.selected_text.text < #longer,
        "shortened from the start: " .. ui.highlight.selected_text.text
    )
    -- Back to the one word, for what follows
    ui.highlight:clear()
    p:close()
    d.wait(0.5)
    d.hold(x, y)
    d.wait(0.5)
    p = top()

    -- Green
    local green = p.cells[4]
    local r = p:cellRect(green)
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1)
    d.check(count() == before + 1, "highlighted")
    d.check(top().name ~= "pbui_selection_popup", "popup closed")
    local added
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.color == "green" and a.drawer then added = a end
    end
    d.check(added ~= nil, "in green")
    d.check(ui.view.highlight.saved_color == "green", "green ringed next time")

    -- A long press on it: its popup, with the bin and green ringed
    d.hold(x, y)
    d.wait(0.5)
    p = top()
    d.check(
        p.name == "pbui_selection_popup" and p.existing and p.trash ~= nil,
        "the highlight's popup, with a bin"
    )
    d.check(p.current_color == "green", "its colour ringed")
    d.check(count() == before + 1, "no new highlight from the long press")
    d.shot("selection-highlight")
    -- Blue
    r = p:cellRect(p.cells[1])
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1)
    d.check(added.color == "blue", "recoloured blue")
    -- Its end dragged on: the highlight takes the new text
    d.hold(x, y)
    d.wait(0.5)
    p = top()
    local text_before = added.text
    e = p["end"].rect
    d.drag(e.x + e.w / 2, e.y + e.h / 2, e.x + e.w / 2 + 200, e.y + e.h / 2)
    d.release(e.x + e.w / 2 + 200, e.y + e.h / 2)
    d.wait(1)
    -- Saved again over its new ends, as KOReader's Select mode extends a highlight
    local extended
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.color == "blue" and a.drawer then extended = a end
    end
    d.check(
        extended and #extended.text > #text_before,
        "highlight extended: " .. tostring(extended and extended.text)
    )
    d.check(extended and extended.datetime == added.datetime, "its date kept")
    d.check(count() == before + 1, "still one highlight")
    p:close()
    d.wait(0.5)
    -- And deleted
    d.hold(x, y)
    d.wait(0.5)
    p = top()
    local t = p.trash
    d.tap(p.panel.x + t.dx + t.size / 2, p.panel.y + t.dy + t.size / 2)
    d.wait(1)
    d.check(count() == before, "deleted")

    -- A dragged selection, then ···: KOReader's own menu
    d.hold_drag(x, y, x + 300, y + 120)
    d.wait(0.5)
    p = top()
    d.check(p.name == "pbui_selection_popup", "the popup for a dragged selection")
    d.check(#p.boxes > 1, "over several lines: " .. #p.boxes)
    d.shot("selection-lines")
    local more = p.buttons[2]
    -- Touched, ··· shows pressed; tapped, it runs once
    d.touch(p.panel.x + more.dx + more.size / 2, p.panel.y + more.dy + more.size / 2)
    d.check(p.pressed == more, "··· pressed on touch")
    d.tap(p.panel.x + more.dx + more.size / 2, p.panel.y + more.dy + more.size / 2)
    d.wait(1)
    local menu = top()
    d.check(menu.name == "pbui_choice" and menu.plain, "the ··· menu, as the firmware's")
    local texts = {}
    for _index, c in ipairs(menu.choices) do
        texts[c.text] = true
    end
    local _ = require("gettext")
    d.check(texts[_("Wikipedia")] and texts[_("Translate")], "KOReader's extras in it")
    d.check(
        not texts[_("Highlight")] and not texts[_("Add note")] and not texts[_("Dictionary")],
        "without what the popup does"
    )
    d.shot("selection-more")
    -- Closed by a tap outside it, which clears the selection
    d.tap(30, 30)
    d.wait(0.5)
    d.check(top().name ~= "pbui_choice", "menu closed")
    d.check(ui.highlight.selected_text == nil, "selection cleared with it")

    -- A highlight's ···: its Style and Details too
    d.hold(x, y)
    d.wait(0.5)
    p = top()
    r = p:cellRect(p.cells[3])
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1)
    d.hold(x, y)
    d.wait(0.5)
    p = top()
    more = p.buttons[2]
    d.tap(p.panel.x + more.dx + more.size / 2, p.panel.y + more.dy + more.size / 2)
    d.wait(1)
    menu = top()
    d.check(
        menu.name == "pbui_choice"
            and menu.choices[1].text == require("gettext").pgettext("Highlight", "Style"),
        "a highlight's menu starts with Style"
    )
    d.shot("selection-highlight-more")
    d.tap(30, 30)
    d.wait(0.5)
    -- Tidy up: delete it
    d.hold(x, y)
    d.wait(0.5)
    p = top()
    local tr = p.trash
    d.tap(p.panel.x + tr.dx + tr.size / 2, p.panel.y + tr.dy + tr.size / 2)
    d.wait(1)
    d.check(count() == before, "deleted again")

    -- A long press on a highlight with a note: its popup too, the comment button its
    -- edit_comment. A tap on it does nothing of its own (the firmware's): no popup, no
    -- KOReader chooser
    d.hold(x, y)
    d.wait(0.5)
    r = top():cellRect(top().cells[2])
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1)
    local noted
    for i, a in ipairs(ui.annotation.annotations) do
        if a.drawer and a.color == "purple" then noted = i end
    end
    ui.annotation.annotations[noted].note = "A note."
    UIManager:setDirty("all", "ui")
    d.wait(1)
    d.check(
        ui.highlight:showChooseHighlightDialog { noted } == false,
        "a tap on a highlight: nothing of its own"
    )
    d.hold(x, y)
    d.wait(0.8)
    p = top()
    d.check(
        p.name == "pbui_selection_popup" and p.existing,
        "a long press on a highlight with a note: the popup"
    )
    d.check(
        p.buttons[1].icon == "edit_comment",
        "its comment button edits the note: " .. tostring(p.buttons[1].icon)
    )
    local tr2 = p.trash
    d.tap(p.panel.x + tr2.dx + tr2.size / 2, p.panel.y + tr2.dy + tr2.size / 2)
    d.wait(1)
    d.check(count() == before, "deleted")

    -- A tap elsewhere closes it and clears the selection
    d.hold(x, y)
    d.wait(0.5)
    d.check(top().name == "pbui_selection_popup", "popup again")
    d.tap(600, 1500)
    d.wait(0.5)
    d.check(top().name ~= "pbui_selection_popup", "closed by a tap elsewhere")
    d.check(ui.highlight.selected_text == nil, "selection cleared")
    d.check(count() == before, "nothing added")
end
