-- Edit screenshot (snappreview.lua, notemode.lua, snapnote.lua), a true edit (unlike the
-- firmware's new square): from the preview, note mode with the camera and the note's own
-- area up again; ✓ after moving it takes it again, the note tied to the new area's word,
-- the old files gone, its date kept; × leaves it; a commented one's highlight moves with
-- it; after a reflow the area comes up where its word now is.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local lfs = require("libs/libkoreader-lfs")
    local Annotations = require("pbui/notes/annotations")
    local NoteMode = require("pbui/notes/notemode")
    local SnapNote = require("pbui/snap/snapnote")
    local SnapFiles = require("pbui/snap/snapfiles")
    local Geom = require("ui/geometry")
    local function Geom_of(x, y)
        return Geom:new { x = x, y = y, w = 0, h = 0 }
    end

    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", nil) -- the help would show on entering
    local m = NoteMode.enter(ui, { quiet = true })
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
    local function noteOf(snap_file)
        for _index, a in ipairs(ui.annotation.annotations) do
            if a.pbui_snapshot and a.pbui_snapshot.file == snap_file then return a end
        end
    end
    local function iconOf(item)
        for _index, note in ipairs(ui.pbui.state.note_icons or {}) do
            if note.item == item then return note end
        end
    end
    local function newest()
        local best
        for _index, a in ipairs(ui.annotation.annotations) do
            if a.pbui_snapshot and (not best or a.pbui_snapshot.file > best.pbui_snapshot.file) then
                best = a
            end
        end
        return best
    end

    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()
    d.pan(b.x + 200, b.y + 300, b.x + 800, b.y + 600)
    d.tap(center(m.snapshot:buttonRect("apply")))
    d.wait(1)
    NoteMode.exit(ui)
    d.wait(1)
    local item = newest()
    local s = item.pbui_snapshot
    d.check(s.word and s.word.box, "its word's box kept with it")
    local count = #ui.annotation.annotations

    -- Edit screenshot: note mode, the camera, its own area up again
    local function edit(it)
        d.tap(center(iconOf(it).frame))
        d.wait(1)
        local p = find("pbui_snap_preview")
        d.tap(center(p:abs(p.edit_rel)))
        d.wait(1.5)
        return NoteMode.state(ui)
    end
    m = edit(item)
    d.check(
        m and m.tool == "camera" and m.snapshot and m.snapshot.editing == item,
        "note mode, the camera, the area up"
    )
    d.check(find("pbui_note_help") == nil, "no help on the way")
    local want = m:toScreen(s.rect)
    local r = m.snapshot:rect()
    d.check(
        math.abs(r.x - want.x) <= 1 and math.abs(r.y - want.y) <= 1 and math.abs(r.w - want.w) <= 1,
        ("where it was: %d,%d %dx%d"):format(r.x, r.y, r.w, r.h)
    )
    d.shot("snapedit-up")

    -- ×: as it was
    d.tap(center(m.snapshot:buttonRect("cancel")))
    d.wait(1)
    d.check(
        m.snapshot == nil and noteOf(s.file) == item and exists(s.file),
        "×: the note as it was"
    )
    NoteMode.exit(ui)
    d.wait(1)

    -- Moved down and ✓: taken again, tied to the new middle word, the old files gone
    m = edit(item)
    r = m.snapshot:rect()
    local cx, cy = r.x + 100, r.y + math.floor(r.h / 2)
    d.pan(cx, cy, cx, cy + 300)
    d.tap(center(m.snapshot:buttonRect("apply")))
    d.wait(1)
    local new = newest()
    local ns = new.pbui_snapshot
    d.check(
        #ui.annotation.annotations == count and new.datetime == item.datetime,
        "one note still, its date kept"
    )
    d.check(
        ns.file ~= s.file
            and exists(ns.file)
            and not exists(s.file)
            and not exists(SnapFiles.CACHE_DIR .. "/" .. s.crop)
            and exists(SnapFiles.CACHE_DIR .. "/" .. ns.crop),
        "new files, the old ones gone"
    )
    d.check(
        ns.rect.y > s.rect.y + 200 and new.page == ns.word.pos0 and ns.word.pos0 ~= s.word.pos0,
        "tied to the new area's word: " .. tostring(ns.word.text)
    )
    d.shot("snapedit-moved")
    NoteMode.exit(ui)
    d.wait(1)

    -- With a comment: its highlight moves with it
    item = SnapNote.addComment(ui, new, "Edited", "green")
    s = item.pbui_snapshot
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    m = edit(item)
    r = m.snapshot:rect()
    cx, cy = r.x + 100, r.y + math.floor(r.h / 2)
    d.pan(cx, cy, cx, cy - 250)
    d.tap(center(m.snapshot:buttonRect("apply")))
    d.wait(1)
    new = newest()
    ns = new.pbui_snapshot
    d.check(
        new.drawer and new.note == "Edited" and new.color == "green" and ns.own_anchor,
        "a highlight with its comment and colour"
    )
    d.check(
        new.pos0 == ns.word.pos0 and new.text == ns.word.text and ns.word.pos0 ~= s.word.pos0,
        "moved to the new area's word: " .. tostring(new.text)
    )
    d.check(
        #ui.annotation.annotations == count and not exists(s.file),
        "one note, the old file gone"
    )
    NoteMode.exit(ui)
    d.wait(1)

    -- After a reflow: up where its word now is
    item, s = new, ns
    local size = ui.document.configurable.font_size
    ui:handleEvent(Event:new("SetFontSize", size + 3))
    d.wait(1.5)
    ui:handleEvent(Event:new("GotoXPointer", item.pos0))
    d.wait(1)
    local box_now = SnapNote.wordBox(ui, s.word)
    d.check(
        box_now and box_now.y ~= s.word.box.y,
        "the word has moved: " .. tostring(box_now and box_now.y)
    )
    m = edit(item)
    r = m.snapshot:rect()
    local was = m:toScreen(
        Geom_of(s.rect.x + box_now.x - s.word.box.x, s.rect.y + box_now.y - s.word.box.y)
    )
    -- Kept on the page: no lower than its height allows
    local bounds = m:snapBounds()
    local expect = math.min(was.y, bounds.y + bounds.h - r.h)
    d.check(
        math.abs(r.y - expect) <= 2 and r.y ~= m:toScreen(s.rect).y,
        ("moved with its word: %d %d"):format(r.y, expect)
    )
    d.shot("snapedit-reflowed")
    d.tap(center(m.snapshot:buttonRect("cancel")))
    d.wait(0.5)
    NoteMode.exit(ui)
    ui:handleEvent(Event:new("SetFontSize", size))
    d.wait(1)

    -- Tidied away
    os.remove(s.file)
    os.remove(SnapFiles.CACHE_DIR .. "/" .. s.crop)
    local i = Annotations.indexOf(ui.highlight, item)
    if i then ui.highlight:deleteHighlight(i) end
    G_reader_settings:saveSetting("pbui_note_help", false)
    d.wait(0.5)
end
