-- The notes' text size: A+ opens the firmware's panel over the header and tabs (×, FONT
-- SIZE, ✓; −, the slider with its ticks, +), the list staying where it was; − and +, a tap
-- and a drag on the slider change the size, the list following; × puts the kept size
-- back, ✓ keeps it.
return function(d)
    local UIManager = require("ui/uimanager")
    local Notes = require("pbui/contents/notes")
    local Screen = require("device").screen
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function grey(x, y)
        return Screen.bb:getPixel(x, y):getColor8().a
    end
    local ui = d.reader()
    G_reader_settings:delSetting(Notes.TEXT_SIZE_SETTING)
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
    ui:handleEvent(require("ui/event"):new("GotoPage", 10))
    d.wait(0.3)
    local xp = ui.document:getXPointer()
    ui.annotation:addItem {
        page = xp,
        pos0 = xp,
        pos1 = xp,
        drawer = "lighten",
        color = "yellow",
        text = "A highlighted line of text.",
        chapter = "Act I",
        datetime = "2026-11-20 10:00:00",
    }
    d.wait(0.5)

    ui.pbui:showContents("notes")
    d.wait(1)
    local c = top()
    local notes = c.tabs[3].list
    d.check(
        notes:textSize() == 1 and notes:mainPt() == 7.2,
        "the firmware's first size to start with"
    )
    local row_y = notes.body.y
    local function tapRect(r)
        d.tap(r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2))
        d.wait(0.6)
    end
    local font
    for _, b in ipairs(c:headerButtons()) do
        if b.id == "font" then font = b end
    end
    tapRect(font.rect)
    local p = c.size_panel
    d.check(p ~= nil, "A+: the panel")
    d.check(notes.body.y == row_y, "the list where it was")
    -- Its look: the lines under the header and the slider's row, a tick at each step between
    -- the ends, the pointer at the first
    d.check(grey(5, c.header_line_y) == 0 and grey(5, c.tabs_line_y) == 0, "the panel's lines")
    local s = p.slider
    local cy = s.rect.y + math.floor((s.rect.h - 1) / 2)
    local ticks = 0
    for i = 1, 3 do
        if grey(s:xAt(i / 4), cy - 10) < 128 then ticks = ticks + 1 end
    end
    d.check(ticks == 3, "three ticks: " .. ticks)
    d.shot("notes-textsize")

    -- +: the next size, the list's text with it
    tapRect(p.plus_rect)
    d.check(notes:textSize() == 2 and notes:mainPt() == 7.68, "+: the second size")
    -- A tap on the slider's end: the largest
    local x1 = select(2, s:ends())
    d.tap(x1, cy)
    d.wait(0.6)
    d.check(notes:textSize() == 5, "a tap at the slider's end: the largest")
    d.shot("notes-textsize-largest")
    -- A drag back to the middle
    local x0 = s:ends()
    d.drag(x1, cy, math.floor((x0 + x1) / 2), cy)
    d.release(math.floor((x0 + x1) / 2), cy)
    d.wait(0.6)
    d.check(notes:textSize() == 3, "dragged to the middle: the third size " .. notes:textSize())
    -- ×: the kept size back, the panel gone
    tapRect(p.close_rect)
    d.check(c.size_panel == nil and notes:textSize() == 1, "×: back to the first")
    d.check(G_reader_settings:readSetting(Notes.TEXT_SIZE_SETTING) == nil, "nothing kept")

    -- Again, + twice and ✓: kept
    tapRect(font.rect)
    p = c.size_panel
    tapRect(p.plus_rect)
    tapRect(p.plus_rect)
    tapRect(p.done_rect)
    d.check(
        c.size_panel == nil and G_reader_settings:readSetting(Notes.TEXT_SIZE_SETTING) == 3,
        "✓: the third kept"
    )
    -- An open row's text at that size
    notes.open[notes.rows[1].item] = true
    notes:refresh()
    d.wait(0.5)
    d.check(
        notes.rows[1].text_box and notes.rows[1].text_box.face.orig_size ~= nil,
        "the open row's text made"
    )
    d.shot("notes-textsize-kept")

    c:onClose()
    G_reader_settings:delSetting(Notes.TEXT_SIZE_SETTING)
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
end
