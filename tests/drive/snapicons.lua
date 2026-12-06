-- Screenshot notes' margin icons (noteicons.lua, notekinds.lua): once saved, the snapshot
-- icon at the screen's edge level with the note's word, in note mode and out of it; it
-- follows the word when the text reflows; gone on another page; a tap opens its preview,
-- a long press its menu; one on a line close below stacks with it; it's on the notes
-- tab.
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
    local function iconFor(item)
        for _index, note in ipairs(ui.pbui.state.note_icons or {}) do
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
    -- With the firmware's notices (Streamline interactions off): ✓ says it's saved
    d.withPrompts(function()
        d.tap(center(m.snapshot:buttonRect("apply")))
        d.wait(1)
        local notice = UIManager._window_stack[#UIManager._window_stack].widget
        d.check(
            notice.name == "pbui_notice"
                and notice.text == "Snapshot of the selected area is saved."
                and notice.icon == "icon_information",
            "✓: the firmware's notice: " .. tostring(notice.name)
        )
        d.shot("snapicons-notice")
        d.wait(3.2)
        d.check(
            UIManager._window_stack[#UIManager._window_stack].widget ~= notice,
            "gone after 3 seconds"
        )
    end)
    local item
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.pbui_snapshot then item = a end
    end
    d.check(item ~= nil, "a screenshot note")
    local icon = iconFor(item)
    d.check(
        icon and icon.icon == "reader_marks_notes_icons_snapshot",
        "its snapshot icon in note mode"
    )
    -- In note mode the page is smaller: level with where the smaller page shows the word
    local line = m:toScreen(wordLine(item))
    d.check(
        icon
            and math.abs(icon.frame.y + icon.frame.h / 2 - (line.y + line.h / 2)) <= 1
            and icon.frame.x == 0,
        "at the screen's edge, level with its word"
    )
    d.shot("snapicons-notemode")

    -- A second one a line or so lower: the two icons stacked, sharing a border, around the
    -- middle of the two lines (the `note-icons-stacked` captures), not one over the other
    local line_h = wordLine(item).h
    d.pan(b.x + 200, b.y + 600 + line_h, b.x + 800, b.y + 900 + line_h)
    d.tap(center(m.snapshot:buttonRect("apply")))
    d.wait(1)
    local second
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.pbui_snapshot and a ~= item then second = a end
    end
    local i1, i2 = iconFor(item), iconFor(second)
    d.check(
        i1 and i2 and i2.frame.y == i1.frame.y + i1.frame.h - require("pbui/base/theme").dp(3),
        ("stacked under it, sharing a border: %s %s"):format(i1 and i1.frame.y, i2 and i2.frame.y)
    )
    -- The stack centred on the middle of the two lines
    local l1, l2 = m:toScreen(wordLine(item)), m:toScreen(wordLine(second))
    local mid = ((l1.y + l1.h / 2) + (l2.y + l2.h / 2)) / 2
    local stack_mid = (i1.frame.y + i2.frame.y + i2.frame.h) / 2
    d.check(
        math.abs(stack_mid - mid) <= 1,
        ("centred on the two lines: %.1f %.1f"):format(stack_mid, mid)
    )
    d.shot("snapicons-stacked")
    os.remove(second.pbui_snapshot.file)
    os.remove(SnapFiles.CACHE_DIR .. "/" .. second.pbui_snapshot.crop)
    table.remove(ui.annotation.annotations, Annotations.indexOf(ui.highlight, second))
    UIManager:setDirty(ui, "ui")
    d.wait(0.5)

    -- Out of note mode: the same, level with the word on the page
    NoteMode.exit(ui)
    d.wait(1)
    icon = iconFor(item)
    line = wordLine(item)
    d.check(
        icon and math.abs(icon.frame.y + icon.frame.h / 2 - (line.y + line.h / 2)) <= 1,
        "reading: level with its word"
    )
    d.shot("snapicons-reading")

    -- A tap: its preview (snappreview.lua); a long press: its menu
    d.tap(center(icon.frame))
    d.wait(0.5)
    d.check(top().name == "pbui_snap_preview", "a tap opens its preview")
    top():onClose()
    d.wait(0.5)
    d.hold(center(icon.frame))
    d.wait(0.5)
    local menu = top()
    local texts = {}
    for _index, ch in ipairs(menu.choices or {}) do
        table.insert(texts, ch.text)
    end
    local _ = require("gettext")
    d.check(
        menu.name == "pbui_choice"
            and table.concat(texts, "|")
                == _("Add comment") .. "|" .. _("View screenshot") .. "|" .. _("Delete note"),
        "a long press: Add comment, View screenshot, Delete note: " .. table.concat(texts, "|")
    )
    d.shot("snapicons-menu")
    -- View screenshot: the preview
    menu:choose(2)
    d.wait(1)
    d.check(top().name == "pbui_snap_preview", "View screenshot opens the preview")
    top():onClose()
    d.wait(0.5)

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
    d.check(
        icon and math.abs(icon.frame.y + icon.frame.h / 2 - (line.y + line.h / 2)) <= 1,
        "after a reflow, still level with its word"
    )
    d.shot("snapicons-reflowed")

    -- Another page: no icon
    ui:handleEvent(Event:new("GotoViewRel", 3))
    d.wait(1)
    d.check(iconFor(item) == nil, "none on another page")

    -- On the notes tab
    local NotesTab = require("pbui/contents/notestab")
    local tab = NotesTab:new { ui = ui }
    tab:collectRows()
    local listed = false
    for _index, row in ipairs(tab.rows or {}) do
        if row.item == item then listed = true end
    end
    d.check(listed, "on the notes tab")

    -- Its menu's Delete note: the note and its files gone
    ui:handleEvent(Event:new("SetFontSize", size))
    d.wait(1.5)
    ui:handleEvent(Event:new("GotoXPointer", item.page))
    d.wait(1)
    local file, crop =
        item.pbui_snapshot.file, SnapFiles.CACHE_DIR .. "/" .. item.pbui_snapshot.crop
    d.hold(center(iconFor(item).frame))
    d.wait(0.5)
    local m2 = top()
    m2:choose(#m2.choices)
    d.wait(1)
    local lfs = require("libs/libkoreader-lfs")
    d.check(
        Annotations.indexOf(ui.highlight, item) == nil
            and not lfs.attributes(file)
            and not lfs.attributes(crop),
        "Delete note: the note and its files gone"
    )
    d.check(iconFor(item) == nil, "its icon gone")
end
