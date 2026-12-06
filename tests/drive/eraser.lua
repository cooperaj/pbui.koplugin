-- The notes an eraser touches (Annotations.highlightsAt, NoteKinds.hasContent): a tap catches
-- every highlight under it, overlapping ones too, each once; a tap on plain text none; a
-- drag catches every mark along its path, its points joined so a quick drag over lines
-- between two points still catches them; which of them carry a note to ask about.
-- Then note mode's eraser (NoteMode:erase): a tap on a plain mark removes it at once; on a
-- comment, the firmware's question quoting it (cut at 50 characters), asked even when
-- streamlined, NO keeps it, YES deletes it; a drag over plain marks and two notes removes
-- the plain ones at once and asks "Delete comments: 2?"; a quick drag (a swipe) erases too
-- and doesn't turn the page.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Annotations = require("pbui/notes/annotations")
    local NoteKinds = require("pbui/notes/notekinds")
    local T = require("ffi/util").template

    local ui = d.reader()
    local hl = ui.highlight
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)

    -- The page's lines, from a selection over most of it
    local _text, boxes = Annotations.textBetween(hl, { x = 150, y = 250 }, { x = 1000, y = 1300 })
    d.check(boxes and #boxes >= 8, "lines on the page: " .. tostring(boxes and #boxes))
    local lines = {}
    for _index, b in ipairs(boxes) do
        local y = math.floor(b.y + b.h / 2)
        if #lines == 0 or y - lines[#lines] > b.h / 2 then table.insert(lines, y) end
    end
    hl:clear()

    local function save(x0, x1, y, note)
        hl.selected_text = Annotations.textBetween(hl, { x = x0, y = y }, { x = x1, y = y })
        return Annotations.saveSelection(
            hl,
            hl.selected_text,
            { color = "yellow", note = note, extend = false }
        )
    end
    -- A phrase, a commented word inside it, a plain mark two lines down, a comment two more
    local phrase = save(200, 900, lines[2])
    local inner = save(520, 540, lines[2], "inside")
    local below = save(200, 900, lines[4])
    local last = save(200, 900, lines[6], "a comment")
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    d.check(phrase and inner and below and last and inner ~= phrase, "four marks saved")

    local function has(list, ...)
        local want = { ... }
        if #list ~= #want then return false end
        local set = {}
        for _index, it in ipairs(list) do
            set[it] = true
        end
        for _index, it in ipairs(want) do
            if not set[it] then return false end
        end
        return true
    end

    -- A tap on the commented word: it and the phrase under it, each once
    local box = Annotations.highlightBoxes(hl, Annotations.indexOf(hl, inner))[1]
    local cx, cy = box.x + box.w / 2, box.y + box.h / 2
    local got = Annotations.highlightsAt(hl, { { x = cx, y = cy } })
    d.check(has(got, phrase, inner), "a tap on overlapping marks: both, once: " .. #got)
    -- The same point twice is still each once
    got = Annotations.highlightsAt(hl, { { x = cx, y = cy }, { x = cx + 1, y = cy } })
    d.check(has(got, phrase, inner), "a short path over them: still both, once: " .. #got)
    -- Plain text: none
    got = Annotations.highlightsAt(hl, { { x = cx, y = lines[3] } })
    d.check(#got == 0, "a tap on plain text: none: " .. #got)

    -- A drag straight down from the phrase's line to the comment's, only its two ends given:
    -- every mark between caught, in the order reached
    got = Annotations.highlightsAt(hl, { { x = cx, y = lines[2] }, { x = cx, y = lines[6] } })
    d.check(has(got, phrase, inner, below, last), "a drag down over four marks: all: " .. #got)
    d.check(got[#got] == last, "in the order reached")
    -- A drag along a line with no marks: none
    got = Annotations.highlightsAt(hl, { { x = 200, y = lines[5] }, { x = 900, y = lines[5] } })
    d.check(#got == 0, "a drag along plain text: none")

    -- Which carry a note
    d.check(
        not NoteKinds.hasContent(phrase) and not NoteKinds.hasContent(below),
        "plain marks: no note"
    )
    d.check(NoteKinds.hasContent(inner) and NoteKinds.hasContent(last), "comments: a note")
    d.check(
        NoteKinds.hasContent { drawer = "lighten", pbui_snapshot = { file = "x" } },
        "a screenshot: a note"
    )
    d.check(
        NoteKinds.hasContent { drawer = "lighten", note = "  " } == false,
        "a blank comment: none"
    )

    for _index, it in ipairs { last, below, inner, phrase } do
        Annotations.delete(hl, it)
    end
    UIManager:setDirty(ui, "ui")
    d.wait(1)

    -- Note mode's eraser
    local NoteMode = require("pbui/notes/notemode")
    local _ = require("gettext")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function exists(it)
        return Annotations.indexOf(hl, it) ~= nil
    end
    phrase = save(200, 900, lines[2])
    local comment = save(200, 900, lines[4], "a comment")
    local long = save(200, 900, lines[6], string.rep("b", 60))
    local plain2 = save(200, 900, lines[8])
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(ui, {})
    d.wait(1.5)
    local function centre(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    d.tap(centre(m:button("eraser").rect))
    d.wait(0.5)
    d.check(m.tool == "eraser", "the eraser chosen")
    -- Where a mark shows on the smaller page
    local function onScreen(it)
        return m:toScreen(Annotations.highlightBoxes(hl, Annotations.indexOf(hl, it))[1])
    end

    -- A plain mark: gone at once, nothing asked
    d.tap(centre(onScreen(phrase)))
    d.wait(1)
    d.check(not exists(phrase) and top() == m, "a tap on a plain mark: gone, nothing asked")

    -- A comment: asked, even streamlined (the default), quoting it; NO keeps it
    G_reader_settings:delSetting("pbui_streamline")
    local r = onScreen(comment)
    d.tap(centre(r))
    d.wait(1)
    local q = top()
    d.check(
        q.name == "pbui_question"
            and q.text == 'This note contains the comment "a comment" Delete comment?',
        "a comment: asked, quoting it: " .. tostring(q.text)
    )
    d.check(q.cells[1].label == _("No") and q.cells[2].label == _("Yes"), "NO | YES")
    d.shot("eraser-question")
    d.button(q, 1)
    d.check(exists(comment), "NO: kept")
    -- YES deletes it
    d.tap(centre(r))
    d.wait(1)
    q = top()
    d.button(q, 2)
    d.check(not exists(comment), "YES: deleted")

    -- A long comment quoted to 50 characters
    d.tap(centre(onScreen(long)))
    d.wait(1)
    q = top()
    d.check(
        q.text
            == 'This note contains the comment "'
                .. string.rep("b", 50)
                .. '..." Delete comment?',
        "cut at 50: " .. tostring(q.text)
    )
    d.button(q, 1)

    -- A drag down over a plain mark and two comments: the plain one at once, then one
    -- question for both
    local second = save(200, 900, lines[10], "another")
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    local a, b2 = onScreen(long), onScreen(second)
    local x = a.x + a.w / 2
    d.pan(x, a.y + a.h / 2, x, b2.y + b2.h / 2)
    d.wait(1)
    q = top()
    d.check(not exists(plain2), "the drag: the plain mark gone at once")
    d.check(
        q.name == "pbui_question" and q.text == T(_("Delete comments: %1?"), 2),
        "one question for both: " .. tostring(q.text)
    )
    d.button(q, 2)
    d.check(not exists(long) and not exists(second), "YES: both deleted")

    -- A quick drag (pans ending in a swipe) erases too, and doesn't turn the page
    local quick = save(200, 900, lines[3])
    UIManager:setDirty(ui, "ui")
    d.wait(1)
    local page = ui.document:getCurrentPage()
    r = onScreen(quick)
    d.swipe(r.x + 5, r.y + r.h / 2, r.x + r.w - 5, r.y + r.h / 2, 2)
    d.wait(1)
    d.check(
        not exists(quick) and ui.document:getCurrentPage() == page and m.erasing == nil,
        "a swipe across a mark: gone, the page not turned"
    )

    NoteMode.exit(ui)
    d.wait(1)
end
