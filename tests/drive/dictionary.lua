-- The dictionary panel in place of KOReader's lookup window: docked at the bottom, the
-- word underlined, the definition scrolling; choose dictionary making one the book's
-- preferred; ···'s font size, note contents and More; the marker saving a GCIDE definition's
-- chosen senses with the text around the word, and removing the note; no pencil; closing,
-- and "No results found". The emulator has no dictionaries, so KOReader's showDict is
-- given results as a lookup would.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local _ = require("gettext")
    require("pbui/dict/dictionary")
    local Options = require("pbui/base/options")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end

    -- An HTML definition saved as text, a line a block (WikDict's en-fr "previously", from
    -- the device: KOReader's htmlToPlainText alone ran it into one line)
    local wikdict = '\n<div>/<font color="gray">ˈpɹiːvi.əsli</font>/, /<font color="gray">ˈpɹivi.əsli</font>/<br>\n'
        .. '<div><font class="grammar" color="green">adverb</font></div>at an earlier time<ol><li><div>antérieurement'
        .. "</div></li><li><div>auparavant</div></li><li><div>précédemment</div></li><li><div>autrefois</div></li>"
        .. "</ol></div>"
    local text = require("pbui/dict/dicttext").html(wikdict)
    d.check(
        text
            == "/ˈpɹiːvi.əsli/, /ˈpɹivi.əsli/\nadverb\nat an earlier time\n1. antérieurement\n2. auparavant"
                .. "\n3. précédemment\n4. autrefois",
        "an HTML definition, a line a block: " .. text
    )
    text = require("pbui/dict/dicttext").html(
        "<b>word</b> <i>n.</i><br>one<p>two</p><ul><li>a</li><li>b</li></ul><link rel=x>end"
    )
    d.check(
        text == "word n.\none\ntwo\n• a\n• b\nend",
        "bullets, paragraphs, other tags dropped: " .. text
    )
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    -- The firmware's full experience, so its message and question show
    G_reader_settings:saveSetting("pbui_streamline", false)

    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local before = #ui.annotation.annotations
    G_reader_settings:delSetting("pbui_dict_note")
    G_reader_settings:delSetting("pbui_dict_font_pt")

    local GCIDE = "GNU Collaborative International Dictionary of English"
    -- Made up, laid out as KOReader's GCIDE is
    local senses = {}
    for i = 1, 6 do
        senses[i] = "<p><b>"
            .. i
            .. ".</b> A building for people to live in, sense "
            .. i
            .. ".</p>"
            .. '<p><i style="color: #33f">A quotation, not a sense.</i> <small>Anon.</small></p>'
    end
    local results = {
        {
            dict = GCIDE,
            word = "house",
            is_html = true,
            definition = '<p><b style="color: #00b">House</b>, <i style="color: #a00">v. i.</i> To take shelter.</p>'
                .. '<p><b style="color: #00b">House</b>, <i style="color: #a00">n.</i> [OE. hous.] '
                .. table.concat(senses),
        },
        { dict = "Test Dictionary", word = "house", definition = "A plain definition." },
    }
    ui.dictionary.enabled_dict_names = { GCIDE, "Test Dictionary" }
    local updated = ui.dictionary.updateSdcvDictNamesOptions
    ui.dictionary.updateSdcvDictNamesOptions = function() end

    -- A word in the upper half: the panel at the bottom
    local x, y = 400, 700
    d.hold(x, y)
    d.wait(0.5)
    local sel = top()
    d.check(sel.name == "pbui_selection_popup", "word selected")
    local boxes = sel.boxes
    sel:close()
    d.wait(0.3)
    ui.dictionary:showDict("house", results, boxes)
    d.wait(1)
    local p = top()
    d.check(p.name == "pbui_dict_panel", "the dictionary panel: " .. tostring(p.name))
    d.check(not p.at_top and p.panel.y + p.panel.h == p.dimen.h, "docked at the bottom")
    d.check(ui.pbui.state.dict == p, "the selection's marks stand aside")
    d.shot("dictionary")

    -- The definition scrolls
    d.check(p.scroll:max() > 0, "long enough to scroll")
    local b = p.body
    d.drag(600, b.y + b.h - 40, 600, b.y + 40)
    d.release(600, b.y + 40)
    d.wait(0.5)
    d.check(p.scroll.offset > 0, "scrolled: " .. p.scroll.offset)

    local function button(action)
        for _index, bt in ipairs(p.buttons) do
            if bt.action == action then return bt end
        end
    end
    local function tapButton(action)
        local r = button(action).rect
        d.tap(r.x + r.w / 2, r.y + r.h / 2)
        d.wait(0.8)
    end
    local function tapChoice(c, i)
        local item = c:itemRect(i)
        d.tap(item.x + 100, item.y + item.h / 2)
        d.wait(0.8)
    end

    -- Choose dictionary: KOReader's dictionaries; the chosen one the book's preferred
    tapButton("choose")
    local c = top()
    d.check(
        c.name == "pbui_choice" and #c.choices == 2 and c.choices[1].checked,
        "the dictionaries, the one shown ticked"
    )
    d.shot("dictionary-choose")
    tapChoice(c, 2)
    -- No message, as the firmware's: the panel again at once
    d.check(top() == p, "chosen: the panel again, no message")
    d.check(p.index == 2 and p:result().dict == "Test Dictionary", "its definition shown")
    d.check(
        ui.dictionary.preferred_dictionaries[1] == "Test Dictionary"
            and ui.doc_settings:readSetting("preferred_dictionaries")[1] == "Test Dictionary",
        "the book's preferred dictionary"
    )
    p:showResult(1)
    d.wait(0.5)

    -- ···: font size, Save as a note, More
    tapButton("more")
    c = top()
    d.check(
        c.name == "pbui_choice" and #c.choices == 3 and c.choices[2].sublist,
        "··· menu: " .. #c.choices
    )
    d.shot("dictionary-more")
    tapChoice(c, 2)
    c = top()
    d.check(
        c.name == "pbui_choice"
            and c.title == _("Save as a note")
            and #c.choices == 4
            and c.choices[4].checked,
        "Save as a note's choices, all ticked"
    )
    d.shot("dictionary-note-modes")
    tapChoice(c, 2)
    d.check(Options.dictNoteMode() == "definition", "word and definition chosen")
    tapButton("more")
    tapChoice(top(), 3)
    c = top()
    d.check(
        c.title == _("More") and c.plain and c.choices[1].text == _("Wikipedia"),
        "More: KOReader's extras"
    )
    d.shot("dictionary-more-extras")
    d.tap(20, 20)
    d.wait(0.5)
    -- Font size: the header's slider, + and done
    tapButton("more")
    tapChoice(top(), 1)
    d.check(top() == p and p.font_mode, "font size over the header")
    local pt = p.font_pt
    -- A button answers across the header's height, shows its press on touch, and a tap after
    -- the touch runs it once
    local plus = button("font_plus")
    local px, py = plus.rect.x + plus.rect.w / 2, p.header.y + 2
    d.touch(px, py)
    d.check(p.pressed == plus, "+ pressed on touch, high in the header")
    d.tap(px, py)
    d.wait(0.8)
    d.check(
        p.pressed == nil and p.font_pt > pt and p.font_pt <= pt + 1.5,
        "touched then tapped: one step, " .. p.font_pt
    )
    pt = p.font_pt
    tapButton("font_plus")
    d.check(
        p.font_pt == math.floor(pt + 0.5) + 1 or p.font_pt == math.floor(pt + 1.5),
        "bigger: " .. p.font_pt
    )
    d.shot("dictionary-font")
    tapButton("font_done")
    d.check(not p.font_mode and button("marker"), "the header back")

    -- Marker: GCIDE's senses to choose from, the first ticked
    G_reader_settings:saveSetting("pbui_dict_note", "all")
    tapButton("marker")
    local s = top()
    d.check(
        s.name == "pbui_def_select" and #s.items == 7 and s:selectedCount() == 1,
        "the senses to choose: " .. tostring(s.items and #s.items)
    )
    d.check(
        s.items[1].pos == _("Verb") and s.items[2].pos == _("Noun"),
        "under their parts of speech"
    )
    d.shot("dictionary-select")
    -- Tick the second (a noun's first sense)
    local it = s.items[2]
    d.tap(s.body.x + 200, s.body.y + s.pad_v + it.y - s.scroll.offset + it.h / 2)
    d.wait(0.5)
    d.check(s:selectedCount() == 2, "two ticked")
    local done
    for _index, bt in ipairs(s.buttons) do
        if bt.action == "done" then done = bt end
    end
    d.tap(done.rect.x + done.rect.w / 2, done.rect.y + done.rect.h / 2)
    d.wait(1)
    d.check(#ui.annotation.annotations == before + 1, "saved to the notes")
    local added
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.pbui_dict then added = a end
    end
    d.check(
        added
            and #added.pbui_dict.senses == 2
            and added.note:find("To take shelter", 1, true)
            and added.note:find("sense 1", 1, true),
        "the chosen senses in the note"
    )
    d.check(
        added and added.pbui_dict.context and added.note:find("“…", 1, true),
        "and the text around the word"
    )
    -- The firmware's message: done icon, the word in bold, 4 seconds
    local saved = top()
    local bold_word
    for _index, w in ipairs(saved.textbox and saved.textbox.words or {}) do
        if w.face ~= saved.textbox.words[1].face then bold_word = (bold_word or "") .. w.text end
    end
    d.check(
        saved.name == "pbui_info"
            and saved.icon == "icon_done"
            and saved.timeout == 4
            and bold_word == p.word,
        "the message: done, the word in bold: "
            .. tostring(saved.name)
            .. " "
            .. tostring(bold_word)
    )
    d.shot("dictionary-saved")
    saved:onClose()
    d.wait(0.3)
    d.check(
        top() == p and p.has_note and button("marker").icon == "remove_marker",
        "the marker now removes it"
    )
    d.shot("dictionary-has-note")

    -- The notes tab shows it as the firmware's
    local NotesTab = require("pbui/contents/notestab")
    local n = NotesTab:new { ui = d.reader() }
    n:collectRows()
    local found
    for _index, row in ipairs(n.rows) do
        if row.item == added then found = row end
    end
    d.check(
        found and found.layout == require("pbui/contents/noterows").dict,
        "a dictionary note on the notes tab"
    )
    -- Open there, with the text around the word long enough that the word is on a later line
    local ctx = added.pbui_dict.context
    local own_before = ctx.before
    ctx.before =
        "Death was standing behind a lectern, poring over a map. He looked at Mort as if he wasn't entirely there, then said "
    p:onClose()
    d.wait(0.5)
    d.reader().pbui:showContents("notes")
    d.wait(1)
    local contents = top()
    local list = contents.tabs[3].list
    for _index, row in ipairs(list.rows) do
        if row.item == added then
            list.open[row.item] = true
            found = row
        end
    end
    list:refresh()
    d.wait(0.5)
    d.check(
        found.context_bb and found.context_bb:getHeight() > 2 * list.m.header_h / 2,
        "the text around the word wraps"
    )
    d.shot("dictionary-notes-tab")
    contents:onClose()
    d.wait(0.5)
    ctx.before = own_before
    -- While reading: a long press on the saved word, its popup's dictionary: the panel on the
    -- highlight it came from offers to remove its note, as the firmware's
    local Annotations = require("pbui/notes/annotations")
    local box =
        Annotations.highlightBoxes(ui.highlight, Annotations.indexOf(ui.highlight, added))[1]
    d.hold(box.x + box.w / 2, box.y + box.h / 2)
    d.wait(0.5)
    local pop = top()
    d.check(pop.name == "pbui_selection_popup" and pop.existing, "the saved word's popup")
    pop.on_action("dictionary")
    d.wait(2)
    local from_popup = top()
    d.check(
        from_popup.name == "pbui_dict_panel" and from_popup.has_note and from_popup.note == added,
        "from its popup: the panel offers to remove its note: " .. tostring(from_popup.name)
    )
    d.check(ui.pbui.state.lookup_item == nil, "taken once")
    from_popup:onClose()
    d.wait(0.5)

    -- The panel again, on the saved word selected again
    ui.highlight.selected_text = { text = added.text, pos0 = added.pos0, pos1 = added.pos1 }
    ui.dictionary:showDict("house", results, boxes)
    d.wait(1)
    p = top()
    d.check(p.has_note, "the saved word's panel offers to remove its note")

    -- Removing it
    tapButton("marker")
    local confirm = top()
    d.check(
        confirm.name == "pbui_confirm" and confirm.cells[2].label == _("OK"),
        "asked first, CANCEL | OK"
    )
    d.button(confirm, 2)
    d.check(#ui.annotation.annotations == before and not p.has_note, "note removed")

    G_reader_settings:delSetting("pbui_streamline")
    ui.dictionary.updateSdcvDictNamesOptions = updated
    ui.dictionary.preferred_dictionaries = {}
    ui.doc_settings:delSetting("preferred_dictionaries")

    -- No pencil: KOReader's dictionaries have no lexemes to list
    d.check(button("edit") == nil, "no pencil")
    -- A tap on the word does nothing
    local wr = p.word_rect
    d.tap(wr.x + 5, wr.y + wr.h / 2)
    d.wait(0.5)
    d.check(top() == p, "a tap on the word leaves the panel as it is")
    p:onClose()
    d.wait(0.5)

    -- A plain highlight, its popup's dictionary, the marker: that highlight becomes the
    -- dictionary note, in place, its colour kept (nothing is selected to save)
    ui.highlight.selected_text = { text = added.text, pos0 = added.pos0, pos1 = added.pos1 }
    local plain = Annotations.saveSelection(
        ui.highlight,
        ui.highlight.selected_text,
        { color = "green", extend = false }
    )
    UIManager:setDirty("all", "ui")
    d.wait(1)
    local count = #ui.annotation.annotations
    -- (the earlier selection's popup, which closing its panel brings back, out of the way)
    while top().name == "pbui_selection_popup" do
        top():onClose()
        d.wait(0.3)
    end
    -- Its popup, as a long press on it opens it
    ui.highlight:showHighlightNoteOrDialog(Annotations.indexOf(ui.highlight, plain))
    d.wait(1)
    pop = top()
    d.check(pop.name == "pbui_selection_popup" and pop.existing, "the plain highlight's popup")
    pop.on_action("dictionary")
    d.wait(2)
    p = top()
    d.check(
        p.name == "pbui_dict_panel" and not p.has_note and p.source == plain,
        "a plain highlight's panel: the marker to save"
    )
    G_reader_settings:saveSetting("pbui_dict_note", "word")
    tapButton("marker")
    d.wait(0.5)
    if top().name == "pbui_info" then
        top():onClose()
        d.wait(0.3)
    end
    d.check(
        plain.pbui_dict ~= nil and #ui.annotation.annotations == count and plain.color == "green",
        "the highlight made the note, in place, still green"
    )
    d.check(p.has_note and p.note == plain, "the marker now removes it")
    p:onClose()
    d.wait(0.5)
    Annotations.delete(ui.highlight, plain)

    -- A highlight with a comment: it keeps its comment, and the dictionary note is a second
    -- note over the same words (the firmware's: two notes, two margin icons)
    ui.highlight.selected_text = { text = added.text, pos0 = added.pos0, pos1 = added.pos1 }
    local commented = Annotations.saveSelection(
        ui.highlight,
        ui.highlight.selected_text,
        { color = "yellow", note = "my comment", extend = false }
    )
    UIManager:setDirty("all", "ui")
    d.wait(1)
    count = #ui.annotation.annotations
    while top().name == "pbui_selection_popup" do
        top():onClose()
        d.wait(0.3)
    end
    ui.highlight:showHighlightNoteOrDialog(Annotations.indexOf(ui.highlight, commented))
    d.wait(1)
    top().on_action("dictionary")
    d.wait(2)
    p = top()
    d.check(
        p.name == "pbui_dict_panel" and not p.has_note and p.source == commented,
        "a comment's panel: the marker to save"
    )
    tapButton("marker")
    d.wait(0.5)
    if top().name == "pbui_info" then
        top():onClose()
        d.wait(0.3)
    end
    local dict_note = p.note
    d.check(
        #ui.annotation.annotations == count + 1
            and commented.note == "my comment"
            and commented.pbui_dict == nil,
        "the comment kept, a second note"
    )
    d.check(
        dict_note
            and dict_note ~= commented
            and dict_note.pbui_dict
            and dict_note.pos0 == commented.pos0
            and dict_note.pos1 == commented.pos1,
        "the dictionary note over the same words"
    )
    -- A long press on that word: the comment's popup, not the dictionary note's
    UIManager:setDirty("all", "ui")
    d.wait(1)
    local cbox =
        Annotations.highlightBoxes(ui.highlight, Annotations.indexOf(ui.highlight, commented))[1]
    local at = Annotations.highlightAtScreen(
        ui.highlight,
        { x = cbox.x + cbox.w / 2, y = cbox.y + cbox.h / 2 }
    )
    d.check(
        at == Annotations.indexOf(ui.highlight, commented),
        "where they overlap, the comment comes first"
    )
    p:onClose()
    d.wait(0.5)
    -- Opened again from the comment (as its popup's dictionary does): the marker removes the
    -- dictionary note beside it
    ui.pbui.state.lookup_item = commented
    ui.dictionary:showDict("house", results, boxes)
    d.wait(1)
    p = top()
    d.check(
        p.name == "pbui_dict_panel" and p.has_note and p.note == dict_note,
        "again: the marker removes the dictionary note"
    )
    p:onClose()
    d.wait(0.5)
    G_reader_settings:delSetting("pbui_dict_note")
    Annotations.delete(ui.highlight, dict_note)
    Annotations.delete(ui.highlight, commented)

    -- A selection over several lines: the header's word on one line
    local long =
        "YOU HAVEN'T HEARD OF THE BAY OF MANTE,\nHAVE YOU? he said.\nNo, sir, said Mort.\nFAMOUS SHIPWRECK THERE."
    ui.dictionary:showDict(long, results, boxes)
    d.wait(1)
    p = top()
    d.check(
        p.name == "pbui_dict_panel" and p.word == require("pbui/dict/dicttext").oneLine(long),
        "the header's word on one line"
    )
    p:onClose()
    d.wait(0.5)

    -- A word in the lower half: the panel still at the bottom; and nothing found
    ui.dictionary:showDict(
        "zzz",
        { { no_result = true, dict = "", word = "zzz", definition = "" } },
        { { x = 300, y = 1300, w = 100, h = 50 } }
    )
    d.wait(1)
    p = top()
    d.check(
        p.name == "pbui_dict_panel" and not p.at_top and p.panel.y + p.panel.h == p.dimen.h,
        "at the bottom for a low word too"
    )
    d.check(p:result() == nil, "no results")
    d.shot("dictionary-none")
    tapButton("exit")
    d.wait(0.5)
    d.check(top() ~= p, "closed with ×")
    G_reader_settings:delSetting("pbui_dict_note")
    G_reader_settings:delSetting("pbui_dict_font_pt")
end
