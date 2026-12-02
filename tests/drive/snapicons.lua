-- Screenshot notes' margin icons (noteicons.lua, notekinds.lua): once saved, the snapshot
-- icon at the screen's edge level with the note's word, in note mode and out of it; it
-- follows the word when the text reflows; gone on another page; a tap opens its preview,
-- a long press nothing yet; the notes tab leaves the note out.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Annotations = require("pbui/annotations")
    local NoteMode = require("pbui/notemode")
    local SnapNote = require("pbui/snapnote")

    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(ui, {})
    d.wait(1)
    local function center(r) return r.x + r.w / 2, r.y + r.h / 2 end
    local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
    local function iconFor(item)
        for _, note in ipairs(ui.pbui_note_icons or {}) do
            if note.item == item then return note end
        end
    end
    -- The word's first line on the screen, as KOReader places it
    local function wordLine(item)
        local w = item.pbui_snapshot.word
        local boxes = ui.document:getScreenBoxesFromPositions(w.pos0, w.pos1, true)
        return Annotations.screenBoxes(ui.highlight, boxes)[1]
    end

    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()
    d.pan(b.x + 200, b.y + 600, b.x + 800, b.y + 900)
    d.tap(center(m.snapshot:buttonRect("apply")))
    d.wait(1)
    local item
    for _, a in ipairs(ui.annotation.annotations) do
        if a.pbui_snapshot then item = a end
    end
    d.check(item ~= nil, "a screenshot note")
    local icon = iconFor(item)
    d.check(icon and icon.icon == "reader_marks_notes_icons_snapshot", "its snapshot icon in note mode")
    -- In note mode the page is smaller: level with where the smaller page shows the word
    local line = m:toScreen(wordLine(item))
    d.check(icon and math.abs(icon.frame.y + icon.frame.h / 2 - (line.y + line.h / 2)) <= 1 and icon.frame.x == 0,
        "at the screen's edge, level with its word")
    d.shot("snapicons-notemode")

    -- Out of note mode: the same, level with the word on the page
    NoteMode.exit(ui)
    d.wait(1)
    icon = iconFor(item)
    line = wordLine(item)
    d.check(icon and math.abs(icon.frame.y + icon.frame.h / 2 - (line.y + line.h / 2)) <= 1, "reading: level with its word")
    d.shot("snapicons-reading")

    -- A tap: its preview (snappreview.lua); a long press: no menu
    local before = top()
    d.tap(center(icon.frame))
    d.wait(0.5)
    d.check(top().name == "pbui_snap_preview", "a tap opens its preview")
    top():onClose()
    d.wait(0.5)
    d.hold(center(icon.frame))
    d.wait(0.5)
    d.check(top() == before, "a long press opens no menu")

    -- The text reflowed (a bigger font): the icon follows its word
    local size = ui.document.configurable.font_size
    ui:handleEvent(Event:new("SetFontSize", size + 4))
    d.wait(1.5)
    local found = ui.document:isXPointerInCurrentPage(item.page)
    if not found then
        ui:handleEvent(Event:new("GotoXPointer", item.page))
        d.wait(1)
    end
    icon = iconFor(item)
    line = wordLine(item)
    d.check(icon and math.abs(icon.frame.y + icon.frame.h / 2 - (line.y + line.h / 2)) <= 1, "after a reflow, still level with its word")
    d.shot("snapicons-reflowed")

    -- Another page: no icon
    ui:handleEvent(Event:new("GotoViewRel", 3))
    d.wait(1)
    d.check(iconFor(item) == nil, "none on another page")

    -- Left out of the notes tab
    local Notes = require("pbui/notes")
    local tab = Notes:new{ ui = ui }
    tab:collectRows()
    local listed = false
    for _, row in ipairs(tab.rows or {}) do
        if row.item == item then listed = true end
    end
    d.check(not listed, "not on the notes tab yet")

    -- Tidied away
    ui:handleEvent(Event:new("SetFontSize", size))
    os.remove(item.pbui_snapshot.file)
    os.remove(SnapNote.CACHE_DIR .. "/" .. item.pbui_snapshot.crop)
    table.remove(ui.annotation.annotations, Annotations.indexOf(ui.highlight, item))
    d.wait(0.5)
end
