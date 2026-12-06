-- Screenshot notes on the Contents screen (notes.lua, contents.lua): on the notes tab, a
-- row with the screenshot icon and its name (Screenshot, then as renamed with its menu's
-- Rename screenshot); open, its date, then its name, the crop framed and the comment if it
-- has one; the filter's Screenshots with its count and the header's icon, and its
-- message when there are none; a row's Delete note takes the files too;
-- the Bookmarks tab leaves screenshot notes out.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local lfs = require("libs/libkoreader-lfs")
    local _ = require("gettext")
    local Annotations = require("pbui/notes/annotations")
    local NoteMode = require("pbui/notes/notemode")
    local SnapNote = require("pbui/snap/snapnote")
    local SnapFiles = require("pbui/snap/snapfiles")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function center(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    local function Notes_empty(n)
        return require("pbui/contents/notestab").FILTERS[n.filter].empty
    end
    local ui = d.reader()
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)

    -- A highlight, a page bookmark, and two screenshots, one with a comment
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(ui, { quiet = true })
    d.wait(1)
    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()
    local snaps = {}
    for _index, y in ipairs { 200, 700 } do
        d.pan(b.x + 200, b.y + y, b.x + 800, b.y + y + 250)
        d.tap(center(m.snapshot:buttonRect("apply")))
        d.wait(1)
    end
    NoteMode.exit(ui)
    d.wait(1)
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.pbui_snapshot then table.insert(snaps, a) end
    end
    snaps[2] = SnapNote.addComment(ui, snaps[2], "Why it matters.", "green")
    local xp = ui.document:getXPointer()
    ui.annotation:addItem {
        page = xp,
        pos0 = xp,
        pos1 = xp,
        drawer = "lighten",
        text = "A plain highlight",
        color = "blue",
    }
    ui:handleEvent(Event:new("GotoPage", 20))
    d.wait(0.5)
    ui.bookmark:toggleBookmark()
    d.wait(0.5)

    -- The Bookmarks tab: the page bookmark only
    ui.pbui:showContents("bookmarks")
    d.wait(1)
    local c = top()
    local bm_rows = c.tabs[2].list.rows and c.tabs[2].list:rows() or {}
    if type(c.tabs[2].list.rows) == "table" then bm_rows = c.tabs[2].list.rows end
    local screenshot_listed = false
    for _index, r in ipairs(bm_rows) do
        if r.item and r.item.pbui_snapshot then screenshot_listed = true end
    end
    d.check(
        #bm_rows == 1 and not screenshot_listed,
        "the Bookmarks tab: the page bookmark alone: " .. #bm_rows
    )
    c:onClose()
    d.wait(1)

    -- The notes tab: the highlight and the two screenshots
    ui.pbui:showContents("notes")
    d.wait(1)
    c = top()
    local notes = c.tabs[3].list
    d.check(#notes.rows == 3, "three notes: " .. #notes.rows)
    local row, crow
    for _index, r in ipairs(notes.rows) do
        if r.item == snaps[1] then row = r end
        if r.item == snaps[2] then crow = r end
    end
    d.check(
        row
            and row.kind.list_icon == "note_screenshot"
            and crow
            and crow.kind.list_icon == "note_screenshot",
        "the screenshots' rows, with the screenshot icon"
    )
    d.check(
        not notes:barColor(row) and notes:barColor(crow) and true,
        "no colour bar without a comment, the comment's with one"
    )

    -- Closed: its name, "Screenshot" to start with
    d.check(SnapNote.title(row.item) == _("Screenshot"), "named Screenshot")

    -- Its long press: Add comment, Rename screenshot, Delete note; renamed
    local ry0 = notes.body.y - notes.scroll.offset + row.y
    d.hold(600, ry0 + 30)
    d.wait(1)
    local rmenu = top()
    local texts = {}
    for _index, ch in ipairs(rmenu.choices or {}) do
        table.insert(texts, ch.text)
    end
    d.check(
        table.concat(texts, "|")
            == _("Add comment") .. "|" .. _("Rename screenshot") .. "|" .. _("Delete note"),
        "its menu: " .. table.concat(texts, "|")
    )
    d.shot("snapnotes-menu")
    rmenu:choose(2)
    d.wait(1)
    local bar
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w.name == "pbui_input_bar" then bar = w end
    end
    d.check(
        bar and bar.selected and bar.input:getText() == _("Screenshot"),
        "the input bar, its name all selected"
    )
    d.shot("snapnotes-rename")
    bar.input:addChars("Duel")
    d.wait(0.3)
    d.check(bar.input:getText() == "Duel" and not bar.selected, "typing replaces it")
    bar:enter()
    d.wait(1)
    d.check(SnapNote.title(snaps[1]) == "Duel", "renamed")
    for _index, r in ipairs(notes.rows) do
        if r.item == snaps[1] then row = r end
        if r.item == snaps[2] then crow = r end
    end

    -- The commented one's long press: Rename screenshot, Edit comment, Delete comment, Delete note
    local cry = notes.body.y - notes.scroll.offset + crow.y
    d.hold(600, cry + 30)
    d.wait(1)
    local cmenu = top()
    texts = {}
    for _index, ch in ipairs(cmenu.choices or {}) do
        table.insert(texts, ch.text)
    end
    local expected_texts = table.concat(
        { _("Rename screenshot"), _("Edit comment"), _("Delete comment"), _("Delete note") },
        "|"
    )
    d.check(
        table.concat(texts, "|") == expected_texts,
        "the commented one's menu: " .. table.concat(texts, "|")
    )
    UIManager:close(cmenu)
    d.wait(0.5)

    -- Open: its name, the crop, the comment
    local function tapRow(r)
        local ry = notes.body.y - notes.scroll.offset + r.y
        d.tap(600, ry + 30)
        d.wait(1)
    end
    tapRow(row)
    d.check(
        notes.open[row.item] and row.snap_bb and row.text_box and row.note_box == nil,
        "open: its crop, no comment"
    )
    tapRow(crow)
    d.check(
        notes.open[crow.item] and crow.snap_bb and crow.note_box ~= nil,
        "the commented one: its crop and comment"
    )
    d.shot("snapnotes-open")

    -- The filter: Screenshots, with its count and icon
    local function tapButton(id)
        for _index, bt in ipairs(c:headerButtons()) do
            if bt.id == id then d.tap(center(bt.rect)) end
        end
        d.wait(1)
        return top()
    end
    local p = tapButton("filter")
    local shot_choice
    for i, ch in ipairs(p.choices) do
        if ch.text == _("Screenshots") then shot_choice = i end
    end
    d.check(
        shot_choice
            and p.choices[shot_choice].count == 2
            and p.choices[shot_choice].icon == "camera",
        "Screenshots in the filter, 2"
    )
    d.check(shot_choice == 4, "after Comments, as the firmware's")
    local r = p:itemRect(shot_choice)
    d.tap(center(r))
    d.wait(1)
    d.check(
        #notes.rows == 2 and c:headerButtons()[1].icon == "filtered_screenshots",
        "only the screenshots, the header's icon"
    )
    d.shot("snapnotes-filtered")

    -- A row's Delete note: the note and its files gone
    local s1 = snaps[1].pbui_snapshot
    local ry = notes.body.y - notes.scroll.offset + row.y
    d.hold(600, ry + 30)
    d.wait(1)
    local menu = top()
    menu:choose(#menu.choices)
    d.wait(1)
    d.check(
        Annotations.indexOf(ui.highlight, snaps[1]) == nil
            and not lfs.attributes(s1.file)
            and not lfs.attributes(SnapFiles.CACHE_DIR .. "/" .. s1.crop),
        "Delete note: the note and its files gone"
    )
    d.check(#notes.rows == 1, "one screenshot left")

    -- None left: the firmware's message
    SnapNote.deleteAll(ui, snaps[2])
    notes:layout(notes.body)
    d.check(
        #notes.rows == 0 and Notes_empty(notes) == _("There are no screenshots in this book yet."),
        "none: its message"
    )
    c:onClose()
    d.wait(1)
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
end
