-- The notes an eraser touches (Annotations.highlightsAt, NoteKinds.hasNote): a tap catches
-- every highlight under it, overlapping ones too, each once; a tap on plain text none; a
-- drag catches every mark along its path, its points joined so a quick drag over lines
-- between two points still catches them; which of them carry a note to ask about.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Annotations = require("pbui/annotations")
    local NoteKinds = require("pbui/notekinds")

    local ui = d.reader()
    local hl = ui.highlight
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)

    -- The page's lines, from a selection over most of it
    local _, boxes = Annotations.textBetween(hl, { x = 150, y = 250 }, { x = 1000, y = 1300 })
    d.check(boxes and #boxes >= 8, "lines on the page: " .. tostring(boxes and #boxes))
    local lines = {}
    for _, b in ipairs(boxes) do
        local y = math.floor(b.y + b.h / 2)
        if #lines == 0 or y - lines[#lines] > b.h / 2 then table.insert(lines, y) end
    end
    hl:clear()

    local function save(x0, x1, y, note)
        hl.selected_text = Annotations.textBetween(hl, { x = x0, y = y }, { x = x1, y = y })
        return Annotations.saveSelection(hl, hl.selected_text, { color = "yellow", note = note, extend = false })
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
        for _, it in ipairs(list) do set[it] = true end
        for _, it in ipairs(want) do if not set[it] then return false end end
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
    d.check(not NoteKinds.hasNote(phrase) and not NoteKinds.hasNote(below), "plain marks: no note")
    d.check(NoteKinds.hasNote(inner) and NoteKinds.hasNote(last), "comments: a note")
    d.check(NoteKinds.hasNote({ drawer = "lighten", pbui_snapshot = { file = "x" } }), "a screenshot: a note")
    d.check(NoteKinds.hasNote({ drawer = "lighten", note = "  " }) == false, "a blank comment: none")

    for _, it in ipairs({ last, below, inner, phrase }) do Annotations.delete(hl, it) end
end
