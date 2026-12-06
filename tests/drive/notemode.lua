-- Note mode, from the menu's Note button: its help until "Do not show"; the marker marks a
-- tapped word in the marker's colour, chosen from the colour popup; a tap on a mark opens
-- its menu (Edit, Comment, Clean); Edit moves its ends with ✓; the eraser removes a mark
-- with a tap; the comment tool saves a word with its comment; swipes turn pages; the notes
-- list opens the notes tab and comes back; × leaves.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local NoteMode = require("pbui/notes/notemode")
    local _ = require("gettext")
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
    local function last()
        return ui.annotation.annotations[count()]
    end
    local function center(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    G_reader_settings:delSetting("pbui_note_help")
    G_reader_settings:saveSetting("highlight_color", "yellow")
    ui.view.highlight.saved_color = "yellow"

    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local before = count()

    -- The menu's Note button
    d.tap(632, 840)
    d.wait(1)
    local menu = top()
    local note_button
    for _index, b in ipairs(menu.bottom_buttons) do
        if b.id == "note" then note_button = b end
    end
    d.tap(center(note_button.cell))
    d.wait(1)
    local m = NoteMode.state(d.reader())
    d.check(m ~= nil and m.tool == "marker", "Note mode, with the marker")
    local help = top()
    d.check(
        help.name == "pbui_note_help" and help.check_rel ~= nil,
        "its help, with Do not show: " .. tostring(help.name)
    )
    d.shot("notemode-help")
    -- A tap beside × leaves it open; Do not show; ×
    d.tap(30, 600)
    d.wait(0.5)
    d.check(top() == help, "a tap outside leaves the help open")
    local r = help.check_rel
    d.tap(help.dialog.x + r.x + r.w / 2, help.dialog.y + r.y + r.h / 2)
    d.wait(0.5)
    d.check(help.checked and G_reader_settings:isFalse("pbui_note_help"), "Do not show ticked")
    local c = help.close_rel
    d.tap(help.dialog.x + c.x + c.w / 2, help.dialog.y + c.y + c.h / 2)
    d.wait(0.8)
    d.check(top() == m, "the help closed, the mode's toolbar on top")
    d.shot("notemode-toolbar")

    -- The marker: a tap on a word marks it. KOReader times a long press (and shows its
    -- icon when it's reached) only when its highlight action isn't "ask"
    local GestureDetector = require("device/gesturedetector")
    local own_action = G_reader_settings:readSetting("default_highlight_action")
    G_reader_settings:saveSetting("default_highlight_action", "highlight")
    d.tap(400, 700)
    d.wait(1)
    d.check(
        count() == before + 1 and last().color == "yellow",
        "a word marked: " .. tostring(last() and last().text)
    )
    d.check(top() == m and not last().text:find(" "), "one word, the mode still on top")
    d.shot("notemode-marked")
    -- However long after the tap, no long-press icon
    d.wait(GestureDetector.LONG_HOLD_INTERVAL_S)
    d.check(not ui.highlight.long_hold_reached, "no long-press icon after a tap")
    G_reader_settings:saveSetting("default_highlight_action", own_action)

    -- A tap on the mark: its menu, Clean removes it
    d.tap(400, 700)
    d.wait(0.8)
    local menu2 = top()
    d.check(menu2.name == "pbui_choice" and #menu2.choices == 3, "the mark's menu")
    d.check(
        menu2.choices[1].text == _("Edit")
            and menu2.choices[2].text == _("Comment")
            and menu2.choices[3].text == _("Clean"),
        "Edit, Comment, Clean"
    )
    d.shot("notemode-mark-menu")
    d.tap(center(menu2:itemRect(3)))
    d.wait(1)
    d.check(count() == before and top() == m, "Clean removed it")

    -- The marker again, while chosen: the colour popup; green
    local mb = m:button("marker")
    -- Touched, a toolbar button shows pressed; tapped, it runs once (the colour popup)
    d.touch(center(mb.rect))
    d.check(m.pressed == mb, "the marker pressed on touch")
    d.tap(center(mb.rect))
    d.wait(1)
    local cd = top()
    d.check(
        cd.name == "pbui_color_dialog" and m:markerIcon() == "marker_arrow_up",
        "the colour popup, the arrow up"
    )
    d.shot("notemode-colors")
    -- A cell takes its first pixel and its last, not the one after
    local Geom = require("ui/geometry")
    local c1 = cd.cells[1].rect
    local function takes(x, dy)
        local t = cd:targetAt(Geom:new { x = x, y = c1.y + dy, w = 0, h = 0 })
        return t ~= nil
    end
    d.check(
        takes(c1.x, 5) and takes(c1.x + c1.w - 1, 5) and not takes(c1.x - 1, 5),
        "a colour's first and last pixel in, the one before out"
    )
    for _index, cell in ipairs(cd.cells) do
        if cell.name == "green" then d.tap(center(cell.rect)) end
    end
    d.wait(0.8)
    d.check(top() == m and ui.view.highlight.saved_color == "green", "green chosen")
    d.tap(400, 700)
    d.wait(1)
    d.check(count() == before + 1 and last().color == "green", "marked in green")

    -- Edit: the end handle dragged along the line, then ✓
    local item = last()
    local word = item.text
    local cfi = item.epubcfi
    d.tap(400, 700)
    d.wait(0.8)
    d.tap(center(top():itemRect(1)))
    d.wait(1)
    local edit = top()
    d.check(edit.name == "pbui_note_edit", "Edit: the handles and × ✓ comment")
    d.shot("notemode-edit")
    local e = edit["end"].rect
    local draws = m.draws or 0
    d.pan(e.x + e.w / 2, e.y + e.h / 2, e.x + e.w / 2 + 300, e.y + e.h / 2)
    d.wait(1)
    d.check((m.draws or 0) == draws, "the page not drawn again while the handles move")
    local ok = edit.buttons[2]
    -- Shown pressed on touch; a tap on the panel between buttons or beside it does nothing
    d.touch(center(edit:buttonRect(ok)))
    d.check(edit.pressed == ok, "✓ pressed on touch")
    d.tap(edit.panel.x + 0, edit.panel.y + edit.panel.h / 2)
    d.check(top() == edit, "a tap on the panel's border does nothing")
    d.tap(center(edit:buttonRect(ok)))
    d.wait(1)
    -- Saved again over its new ends, as KOReader's Select mode extends a highlight
    local moved = last()
    d.check(
        top() == m and count() == before + 1 and #moved.text > #word,
        "✓ moved the mark's end: " .. moved.text
    )
    d.check(
        moved.color == item.color and moved.datetime == item.datetime,
        "its colour and date kept"
    )
    item = moved
    -- As KOReader's own updateHighlight: its epubcfi follows, where this KOReader keeps one
    local doc = ui.document
    if doc.getEPubCFIRangeFromXPointers then
        d.check(
            cfi ~= nil
                and item.epubcfi == doc:getEPubCFIRangeFromXPointers(item.pos0, item.pos1)
                and item.epubcfi ~= cfi,
            "the epubcfi moved with it: " .. tostring(item.epubcfi)
        )
    end

    -- The eraser: a tap on the mark removes it, without asking
    d.tap(center(m:button("eraser").rect))
    d.wait(0.8)
    d.check(m.tool == "eraser", "the eraser chosen")
    d.tap(400, 700)
    d.wait(1)
    d.check(count() == before and top() == m, "erased without asking")
    -- A tap on a word with the eraser does nothing
    d.tap(400, 700)
    d.wait(0.8)
    d.check(count() == before and top() == m, "the eraser leaves words be")

    -- Comment: a word, its comment saved with it
    d.tap(center(m:button("comment").rect))
    d.wait(0.8)
    d.tap(400, 700)
    d.wait(1)
    local cdlg = find("pbui_comment_dialog")
    d.check(cdlg ~= nil, "comment: the comment dialog")
    cdlg.input:addChars("A note.")
    d.wait(0.3)
    local sr = cdlg:abs(cdlg.right_rel)
    d.tap(center(sr))
    d.wait(1)
    d.check(count() == before + 1 and last().note == "A note.", "saved with its comment")
    d.check(top() == m, "back to the mode")
    -- Its menu says View comment
    d.tap(400, 700)
    d.wait(0.8)
    d.check(
        top().name == "pbui_choice" and top().choices[2].text == _("View comment"),
        "View comment for a mark with one"
    )
    -- View comment shows it, DELETE | EDIT (as the margin icon's tap), not the editor
    local vr = top():itemRect(2)
    d.tap(vr.x + 100, vr.y + vr.h / 2)
    d.wait(1)
    local view
    for _index, w in ipairs(UIManager._window_stack) do
        if w.widget.name == "pbui_comment_dialog" then view = w.widget end
    end
    d.check(
        view and view.state == "View" and view.input:getText() == "A note.",
        "View comment: the comment shown"
    )
    view:onClose()
    d.wait(0.5)

    -- A menu closing over the page doesn't scale it again; a new mark does
    local scales = m.scales or 0
    d.tap(400, 700)
    d.wait(0.8)
    top():onCancel()
    d.wait(0.8)
    d.check((m.scales or 0) == scales, "the page not scaled again under a closed menu")
    d.tap(center(m:button("eraser").rect))
    d.wait(0.5)
    d.tap(400, 700)
    d.wait(1)
    -- The mark has a comment: the firmware's question first, then YES
    local q = top()
    d.check(q.name == "pbui_question", "the eraser on a mark with a comment: asked")
    d.button(q, 2)
    d.check((m.scales or 0) > scales, "scaled again for the erased mark")
    d.tap(center(m:button("comment").rect))
    d.wait(0.5)

    -- A swipe turns the page
    local page = d.reader():getCurrentPage()
    d.swipe(1000, 900, 200, 900)
    d.wait(1)
    d.check(
        d.reader():getCurrentPage() ~= page and top() == m,
        "a swipe turned the page, still in the mode"
    )

    -- Quick page turns: the way back shows at the bottom left, and ↶ goes back
    page = d.reader():getCurrentPage()
    for _count = 1, 3 do
        d.swipe(1000, 900, 200, 900)
        d.wait(0.4)
    end
    d.wait(1)
    local jb = d.reader().pbui.state.jumpback
    d.check(
        jb and jb.layout ~= nil and d.reader():getCurrentPage() ~= page,
        "the way back shows after quick turns"
    )
    d.shot("notemode-jumpback")
    d.tap(center(jb.layout.back))
    d.wait(1.5)
    d.check(
        d.reader():getCurrentPage() == page and top() == m,
        "↶ went back, still in the mode: " .. d.reader():getCurrentPage()
    )

    -- The notes list: the notes tab, and back
    d.tap(center(m:button("list").rect))
    d.wait(1.5)
    local contents = top()
    d.check(contents ~= m and contents.tab == "notes", "the notes tab: " .. tostring(contents.tab))
    contents:onClose()
    d.wait(1)
    d.check(top() == m and NoteMode.state(d.reader()) == m, "back in the mode")

    -- ? shows the help without Do not show
    d.tap(center(m:button("help").rect))
    d.wait(1)
    d.check(
        top().name == "pbui_note_help" and top().check_rel == nil,
        "? : the help, without Do not show"
    )
    top():onClose()
    d.wait(0.5)

    -- ×
    d.tap(center(m:button("close").rect))
    d.wait(1)
    d.check(NoteMode.state(d.reader()) == nil and top() == d.reader(), "× left the mode")
    d.shot("notemode-left")
end
