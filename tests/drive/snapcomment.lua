-- A screenshot note's comment (snapnote.lua, notedialogs.lua, snappreview.lua): the
-- preview's add comment opens the comment dialog; saved, the page bookmark becomes a
-- highlight on its word with the note and colour (its date and screenshot kept), the
-- preview opens again with the comment under the crop and no add comment, and the margin
-- icon has the bubble; a tap on the comment edits it; DELETE takes it back to a bookmark;
-- its word's popup has the bin, note mode's eraser asks first, and its mark menu has no
-- Clean, and Comment (no View comment) starts a second note over the word.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Annotations = require("pbui/notes/annotations")
    local NoteMode = require("pbui/notes/notemode")
    local SnapFiles = require("pbui/snap/snapfiles")

    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(ui, {})
    d.wait(1)
    local function center(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function find(name)
        for i = #UIManager._window_stack, 1, -1 do
            local w = UIManager._window_stack[i].widget
            if w.name == name then return w end
        end
    end
    local function tapRel(w, rel)
        d.tap(center(w:abs(rel)))
        d.wait(1)
    end
    local function snapNotes()
        local out = {}
        for _index, a in ipairs(ui.annotation.annotations) do
            if a.pbui_snapshot then table.insert(out, a) end
        end
        return out
    end
    local function iconOf(snap)
        for _index, note in ipairs(ui.pbui.state.note_icons or {}) do
            if note.item.pbui_snapshot == snap then return note end
        end
    end

    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()
    d.pan(b.x + 200, b.y + 600, b.x + 800, b.y + 900)
    d.tap(center(m.snapshot:buttonRect("apply")))
    d.wait(1)
    NoteMode.exit(ui)
    d.wait(1)
    local item = snapNotes()[1]
    local snap = item.pbui_snapshot
    local datetime = item.datetime
    local count = #ui.annotation.annotations

    -- The preview's add comment: the comment dialog
    d.tap(center(iconOf(snap).frame))
    d.wait(1)
    local p = top()
    d.check(
        p.name == "pbui_snap_preview" and p.add_rel ~= nil and p.comment_rel == nil,
        "the preview, with add comment"
    )
    tapRel(p, p.add_rel)
    local c = find("pbui_comment_dialog")
    d.check(c ~= nil and not c.editing, "the comment dialog, for a new comment")
    c.input:addChars("Why the duel starts.")
    d.wait(0.3)
    tapRel(c, c.cells[2].rel)
    tapRel(c, c.right_rel)

    -- A highlight on its word now, with the note and colour, its date and screenshot kept
    local notes = snapNotes()
    item = notes[1]
    d.check(#notes == 1 and #ui.annotation.annotations == count, "still one note")
    d.check(
        item.drawer ~= nil and item.note == "Why the duel starts." and item.color == c.colors[2],
        "a highlight with its note and colour: " .. tostring(item.color)
    )
    d.check(
        item.pbui_snapshot == snap and snap.own_anchor and item.datetime == datetime,
        "its screenshot and date kept"
    )
    d.check(
        item.pos0 == snap.word.pos0 and item.text == snap.word.text,
        "on its word: " .. tostring(item.text)
    )
    p = find("pbui_snap_preview")
    d.check(
        p and p.item == item and p.comment_rel ~= nil and p.add_rel == nil,
        "the preview again, with the comment and no add comment"
    )
    d.shot("snapcomment-preview")
    p:onClose()
    d.wait(1)
    d.check(
        iconOf(snap) and iconOf(snap).icon == "reader_marks_notes_icons_snapshot_comment",
        "its icon with the bubble"
    )
    d.shot("snapcomment-page")

    -- A tap on the comment edits it
    d.tap(center(iconOf(snap).frame))
    d.wait(1)
    p = top()
    tapRel(p, p.comment_rel)
    c = find("pbui_comment_dialog")
    d.check(
        c ~= nil and c.editing and c.input:getText() == "Why the duel starts.",
        "its comment to edit"
    )
    c.input:addChars(" Really.")
    d.wait(0.3)
    tapRel(c, c.right_rel)
    d.check(item.note == "Why the duel starts. Really.", "edited")
    p = find("pbui_snap_preview")
    d.check(p and p.item == item, "the preview again")
    p:onClose()
    d.wait(1)

    -- Its icon's long press: the firmware's menu for a commented screenshot
    d.hold(center(iconOf(snap).frame))
    d.wait(0.8)
    local hold_menu = top()
    local texts = {}
    for _index, ch in ipairs(hold_menu.choices or {}) do
        table.insert(texts, ch.text)
    end
    local _ = require("gettext")
    local want = {
        _("View comment"),
        _("Edit comment"),
        _("Delete comment"),
        _("Edit borders"),
        _("View screenshot"),
        _("Delete screenshot"),
        _("Delete note"),
    }
    d.check(
        hold_menu.name == "pbui_choice" and table.concat(texts, "|") == table.concat(want, "|"),
        "its menu: " .. table.concat(texts, "|")
    )
    d.shot("snapcomment-menu")
    UIManager:close(hold_menu)
    d.wait(0.5)

    -- Its highlight moved (as Edit borders does): the anchor follows it
    local w = snap.word
    local moved = Annotations.moveHighlight(ui.highlight, item, {
        text = item.text,
        pos0 = w.pos0,
        pos1 = ui.document:getNextVisibleWordEnd(w.pos1) or w.pos1,
    })
    d.check(
        moved ~= item
            and moved.pbui_snapshot == snap
            and snap.word.pos1 == moved.pos1
            and snap.word.box ~= nil,
        "moved: its anchor the highlight's new ends"
    )
    item = moved

    -- Its word's popup (a long press; a tap on a highlight does nothing of its own), with
    -- the bin (snapdelete.lua presses it)
    local box = Annotations.highlightBoxes(ui.highlight, Annotations.indexOf(ui.highlight, item))[1]
    d.hold(center(box))
    d.wait(1)
    local popup = top()
    d.check(
        popup.name == "pbui_selection_popup" and popup.existing and popup.trash ~= nil,
        "its word's popup, with the bin"
    )
    popup:close()
    d.wait(0.5)

    -- Note mode: the eraser asks before it goes (it has a comment), NO leaves it; its menu
    -- is Edit, Comment (a second note), Clean (the comment and mark go, the screenshot stays)
    m = NoteMode.enter(ui, {})
    d.wait(1)
    d.tap(center(m:button("eraser").rect))
    d.wait(0.5)
    local sbox = m:toScreen(box)
    d.tap(center(sbox))
    d.wait(1)
    local q = top()
    d.check(q.name == "pbui_question", "the eraser asks")
    d.button(q, 1)
    d.check(Annotations.indexOf(ui.highlight, item) ~= nil, "NO leaves it")
    d.tap(center(m:button("marker").rect))
    d.wait(0.5)
    d.tap(center(sbox))
    d.wait(1)
    local menu = top()
    local mtexts = {}
    for _index, ch in ipairs(menu.choices or {}) do
        table.insert(mtexts, ch.text)
    end
    local _ = require("gettext")
    -- As the firmware's: Comment, not View comment, and it starts a new comment
    d.check(
        menu.name == "pbui_choice"
            and table.concat(mtexts, "|")
                == _("Edit") .. "|" .. _("Comment") .. "|" .. _("Clean"),
        "its menu: Edit, Comment (no View comment), Clean: " .. table.concat(mtexts, "|")
    )
    local before_n, note_was = #ui.annotation.annotations, item.note
    menu:choose(2)
    d.wait(1)
    c = find("pbui_comment_dialog")
    d.check(c ~= nil and c.state == "Create", "Comment: the dialog for a new comment")
    c.input:addChars("A second note.")
    d.wait(0.3)
    tapRel(c, c.right_rel)
    d.wait(1)
    local second
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.note == "A second note." then second = a end
    end
    d.check(
        #ui.annotation.annotations == before_n + 1
            and second ~= nil
            and not second.pbui_snapshot
            and second.text:find(snap.word.text, 1, true) ~= nil
            and Annotations.indexOf(ui.highlight, item) ~= nil
            and item.note == note_was,
        "a second note over the word; the screenshot's comment kept"
    )
    if second then ui.highlight:deleteHighlight(Annotations.indexOf(ui.highlight, second)) end
    d.wait(0.5)

    -- Clean: the comment and the highlight on its word go, the screenshot stays (a page
    -- bookmark at its word, its files kept)
    d.tap(center(sbox))
    d.wait(1)
    top():choose(3)
    d.wait(1)
    local cleaned = snapNotes()
    d.check(
        #cleaned == 1
            and cleaned[1].drawer == nil
            and cleaned[1].note == nil
            and cleaned[1].pbui_snapshot == snap
            and cleaned[1].page == snap.word.pos0
            and Annotations.indexOf(ui.highlight, item) == nil,
        "Clean: a plain screenshot at its word again"
    )
    local lfs = require("libs/libkoreader-lfs")
    d.check(lfs.attributes(snap.file, "mode") == "file", "Clean: its image kept")
    -- Commented again, for what follows
    require("pbui/snap/snapnote").addComment(ui, cleaned[1], note_was, "yellow")
    d.wait(0.5)
    NoteMode.exit(ui)
    d.wait(1)

    -- DELETE: back to a page bookmark at its word
    d.tap(center(iconOf(snap).frame))
    d.wait(1)
    p = top()
    tapRel(p, p.comment_rel)
    c = find("pbui_comment_dialog")
    tapRel(c, c.left_rel)
    notes = snapNotes()
    item = notes[1]
    d.check(
        #notes == 1 and item.drawer == nil and item.note == nil and item.page == snap.word.pos0,
        "comment deleted: a page bookmark at its word again"
    )
    d.check(
        item.pbui_snapshot == snap and not snap.own_anchor and item.datetime == datetime,
        "its screenshot and date kept"
    )
    p = find("pbui_snap_preview")
    d.check(p and p.add_rel ~= nil and p.comment_rel == nil, "the preview again, add comment back")
    p:onClose()
    d.wait(1)
    d.check(
        iconOf(snap) and iconOf(snap).icon == "reader_marks_notes_icons_snapshot",
        "its icon without the bubble"
    )
    d.check(not ui.bookmark:isPageBookmarked(), "the page still not bookmarked by it")

    -- Tidied away
    os.remove(snap.file)
    os.remove(SnapFiles.CACHE_DIR .. "/" .. snap.crop)
    table.remove(ui.annotation.annotations, Annotations.indexOf(ui.highlight, item))
    d.wait(0.5)
end
