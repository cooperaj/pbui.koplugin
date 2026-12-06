-- Deleting a screenshot note from its preview (snappreview.lua, snapnote.lua,
-- commondialog.lua): without a comment the trash deletes it at once, with its files; with
-- one, the firmware's dialog (DELETE ALL | DELETE SCREENSHOT | DELETE COMMENT): × leaves it
-- all, DELETE COMMENT takes it back to a bookmark with the preview still open, DELETE
-- SCREENSHOT leaves a plain comment highlight without the files, DELETE ALL takes the lot.
-- And the bin on its word's popup takes the lot at once.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local lfs = require("libs/libkoreader-lfs")
    local _ = require("gettext")
    local Annotations = require("pbui/notes/annotations")
    local NoteMode = require("pbui/notes/notemode")
    local SnapNote = require("pbui/snap/snapnote")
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
    local function exists(path)
        return lfs.attributes(path, "mode") == "file"
    end
    local function find(name)
        for i = #UIManager._window_stack, 1, -1 do
            local w = UIManager._window_stack[i].widget
            if w.name == name then return w end
        end
    end
    local function files(s)
        return s.file, SnapFiles.CACHE_DIR .. "/" .. s.crop
    end
    local function iconOf(snap)
        for _index, note in ipairs(ui.pbui.state.note_icons or {}) do
            if note.item.pbui_snapshot == snap then return note end
        end
    end

    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()
    local taken = {}
    -- Four screenshots, on lines far enough apart
    for i, y in ipairs { 100, 450, 800, 1150 } do
        d.pan(b.x + 200, b.y + y, b.x + 800, b.y + y + 150)
        d.tap(center(m.snapshot:buttonRect("apply")))
        d.wait(1)
        for _index, a in ipairs(ui.annotation.annotations) do
            if a.pbui_snapshot and not taken[a] then
                taken[a] = i
                taken[i] = a
            end
        end
    end
    NoteMode.exit(ui)
    d.wait(1)
    -- The last three with comments
    local snaps = {}
    for i = 1, 4 do
        local item = taken[i]
        snaps[i] = item.pbui_snapshot
        if i > 1 then taken[i] = SnapNote.addComment(ui, item, "Comment " .. i, "yellow") end
    end
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    local function preview(i)
        d.tap(center(iconOf(snaps[i]).frame))
        d.wait(1)
        return find("pbui_snap_preview")
    end
    local function trash(p)
        d.tap(center(p:abs(p.trash_rel)))
        d.wait(1)
    end

    -- No comment: gone at once, with its files
    local f1, c1 = files(snaps[1])
    d.check(exists(f1) and exists(c1), "the first's files there")
    trash(preview(1))
    d.check(
        find("pbui_snap_preview") == nil and find("pbui_common_dialog") == nil,
        "deleted at once, the preview closed"
    )
    d.check(
        Annotations.indexOf(ui.highlight, taken[1]) == nil and not exists(f1) and not exists(c1),
        "the note and its files gone"
    )
    d.check(iconOf(snaps[1]) == nil, "its icon gone")

    -- With a comment: the dialog; × leaves it all
    local p = preview(2)
    trash(p)
    local dlg = find("pbui_common_dialog")
    d.check(dlg and dlg.title == _("Screenshot") and #dlg.buttons == 3, "the three-button dialog")
    d.check(
        dlg.text == _("Do you want to delete the whole note, comment or screenshot?"),
        "its question"
    )
    d.shot("snapdelete-dialog")
    -- × is shown pressed as the finger comes down
    d.touch(center(dlg:abs(dlg.close_rel)))
    d.check(dlg.pressed == "close", "× pressed on touch")
    d.tap(center(dlg:abs(dlg.close_rel)))
    d.wait(1)
    d.check(
        find("pbui_common_dialog") == nil
            and find("pbui_snap_preview") == p
            and taken[2].note == "Comment 2",
        "× leaves it all"
    )

    -- DELETE COMMENT: back to a bookmark, the preview still open, the files kept
    trash(p)
    dlg = find("pbui_common_dialog")
    d.button(dlg, 3)
    local p2 = find("pbui_snap_preview")
    local f2, c2 = files(snaps[2])
    d.check(
        p2
            and p2 ~= p
            and p2.item.drawer == nil
            and p2.item.pbui_snapshot == snaps[2]
            and p2.add_rel ~= nil,
        "DELETE COMMENT: a bookmark again, the preview open on it"
    )
    d.check(exists(f2) and exists(c2), "its files kept")
    p2:onClose()
    d.wait(1)
    taken[2] = p2.item

    -- DELETE SCREENSHOT: a plain comment highlight, no files
    local f3, c3 = files(snaps[3])
    p = preview(3)
    trash(p)
    dlg = find("pbui_common_dialog")
    d.button(dlg, 2)
    local item3 = taken[3]
    d.check(find("pbui_snap_preview") == nil, "DELETE SCREENSHOT closed the preview")
    d.check(
        Annotations.indexOf(ui.highlight, item3)
            and item3.pbui_snapshot == nil
            and item3.note == "Comment 3",
        "a plain comment highlight left"
    )
    d.check(not exists(f3) and not exists(c3), "its files gone")
    local icon3
    for _index, note in ipairs(ui.pbui.state.note_icons or {}) do
        if note.item == item3 then icon3 = note end
    end
    d.check(icon3 and icon3.icon == "reader_marks_notes_icons_comment", "its icon a comment's")

    -- DELETE ALL: the lot
    local f4, c4 = files(snaps[4])
    p = preview(4)
    trash(p)
    dlg = find("pbui_common_dialog")
    d.button(dlg, 1)
    d.check(
        find("pbui_snap_preview") == nil and Annotations.indexOf(ui.highlight, taken[4]) == nil,
        "DELETE ALL: the note gone"
    )
    d.check(not exists(f4) and not exists(c4), "its files gone")
    d.shot("snapdelete-after")

    -- Its word's popup's bin: the whole note at once, with its files (the second, a
    -- bookmark again since DELETE COMMENT, commented again: a highlight on its word)
    taken[2] = SnapNote.addComment(ui, taken[2], "Comment again", "yellow")
    d.wait(1)
    local fb, cb = files(snaps[2])
    local i2 = Annotations.indexOf(ui.highlight, taken[2])
    local box2 = Annotations.highlightBoxes(ui.highlight, i2)[1]
    d.hold(center(box2))
    d.wait(1)
    local pp = UIManager._window_stack[#UIManager._window_stack].widget
    d.check(pp.name == "pbui_selection_popup" and pp.trash ~= nil, "its word's popup has the bin")
    local t = pp.trash
    d.tap(pp.panel.x + t.dx + t.size / 2, pp.panel.y + t.dy + t.size / 2)
    d.wait(1)
    d.check(
        Annotations.indexOf(ui.highlight, taken[2]) == nil and not exists(fb) and not exists(cb),
        "the bin: the note and its files gone"
    )

    -- Tidied away
    local f, c = files(snaps[2])
    os.remove(f)
    os.remove(c)
    for _index, it in ipairs { taken[2], item3 } do
        local i = Annotations.indexOf(ui.highlight, it)
        if i then
            if it.drawer then
                ui.highlight:deleteHighlight(i)
            else
                table.remove(ui.annotation.annotations, i)
            end
        end
    end
    d.wait(0.5)
end
