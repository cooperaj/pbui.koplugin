-- The notes' margin icons (noteicons.lua): comment and dictionary icons, taps and long presses
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local _ = require("gettext")
    local Annotations = require("pbui/notes/annotations")
    local NoteMode = require("pbui/notes/notemode")
    local Screen = require("device").screen
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function find(name)
        for i = #UIManager._window_stack, 1, -1 do
            local w = UIManager._window_stack[i].widget
            if w.name == name then return w end
        end
    end
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    local hl = ui.highlight
    local function icons()
        return ui.pbui.state.note_icons or {}
    end
    local function dark(px, py)
        return Screen.bb:getPixel(px, py):getColor8().a < 128
    end
    local function centre(r)
        return r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)
    end

    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)

    -- Saves the word at x, y as a highlight, with a note if given
    local function mark(x, y, note)
        d.hold(x, y)
        d.wait(0.5)
        local p = top()
        if p.name ~= "pbui_comment_dialog" and p.close then p:close() end
        Annotations.saveSelection(hl, hl.selected_text, { color = "yellow", note = note })
        hl:clear()
        UIManager:setDirty("all", "ui")
        d.wait(1)
    end

    -- A comment saved as on the device's KOReader (v2026.07.2), whose saveHighlight(true)
    -- puts a new selection, without the note, in place of the one it extends: the note
    -- still saved (Annotations.saveSelection's shim)
    local own_save = hl.saveHighlight
    hl.saveHighlight = function(h, extend)
        if extend and h.selected_text then
            local copy = {}
            for k, v in pairs(h.selected_text) do
                if k ~= "note" and k ~= "color" then copy[k] = v end
            end
            h.selected_text = copy
        end
        return own_save(h, extend)
    end
    d.hold(700, 1400)
    d.wait(0.5)
    if top().close and top().name ~= "pbui_note_mode" then top():close() end
    Annotations.saveSelection(hl, hl.selected_text, { color = "yellow", note = "kept" })
    hl.saveHighlight = own_save
    d.wait(1)
    local kept
    for i, a in ipairs(ui.annotation.annotations) do
        if a.note == "kept" then kept = i end
    end
    d.check(kept ~= nil, "a new comment keeps its note on the device's KOReader")
    if kept then hl:deleteHighlight(kept) end
    UIManager:setDirty("all", "ui")
    d.wait(1)

    -- The icon's ink alone: what's beneath shows through its light parts (the device's
    -- theme icons have their transparent pixels white, so drawn as they are they hid the
    -- page under them)
    do
        local Blitbuffer = require("ffi/blitbuffer")
        local Geom = require("ui/geometry")
        local Icons = require("pbui/base/icons")
        local name = "reader_marks_notes_icons_comment"
        local size = Icons.size(name)
        local grey = Blitbuffer.new(size.w, size.h, Blitbuffer.TYPE_BB8)
        grey:fill(Blitbuffer.Color8(128))
        require("pbui/base/draw").iconInk(
            grey,
            name,
            Geom:new { x = 0, y = 0, w = size.w, h = size.h }
        )
        local through, inked = 0, 0
        for py = 0, size.h - 1 do
            for px = 0, size.w - 1 do
                local v = grey:getPixel(px, py):getColor8().a
                if v == 128 then
                    through = through + 1
                elseif v < 64 then
                    inked = inked + 1
                end
            end
        end
        grey:free()
        d.check(
            through > size.w * size.h / 2 and inked > 0,
            "the icon's ink alone, the page through the rest: "
                .. through
                .. " kept, "
                .. inked
                .. " inked"
        )
    end

    -- A marker alone: no icon
    mark(500, 500)
    d.check(#icons() == 0, "a marker alone has no icon: " .. #icons())

    -- A comment: its icon, black-framed at the left edge, level with its line
    mark(500, 900, "a comment")
    local n = icons()[1]
    d.check(#icons() == 1 and n.kind == "comment", "a comment's icon: " .. #icons())
    local line = n.line
    local fy = n.frame.y + math.floor(n.frame.h / 2)
    d.check(
        n.frame.x == 0 and math.abs(fy - (line.y + math.floor(line.h / 2))) <= 1,
        "at the left edge, centred on the first line: frame "
            .. n.frame.y
            .. "+"
            .. n.frame.h
            .. ", line "
            .. line.y
            .. "+"
            .. line.h
    )
    d.check(
        dark(n.frame.x + 1, fy) and dark(n.frame.x + n.frame.w - 2, fy),
        "its frame drawn black"
    )
    d.shot("noteicons-comment")

    -- A tap: pressed for a moment (the _inv icon), then the comment shown, DELETE | EDIT
    local cx, cy = centre(n.frame)
    local light_before = not dark(cx, cy)
    local Geom = require("ui/geometry")
    require("pbui/notes/noteicons").onTap(
        d.reader(),
        { ges = "tap", pos = Geom:new { x = cx, y = cy, w = 0, h = 0 } }
    )
    d.check(light_before and dark(cx, cy), "pressed: the icon inverted at once")
    d.wait(1)
    d.check(not dark(cx, cy), "then drawn back, under the dialog")
    d.wait(1)
    local c
    c = find("pbui_comment_dialog")
    d.check(
        c and c.state == "View" and c.input:getText() == "a comment",
        "a tap shows the comment: " .. tostring(c.name) .. " " .. tostring(c.state)
    )
    d.check(c.cells == nil and c.more_rel == nil, "no colours or ··· while viewing")
    d.shot("noteicons-view")
    -- EDIT: the editing form
    local r = c:abs(c.right_rel)
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1.2)
    local e = find("pbui_comment_dialog")
    d.check(e and not e.viewing and e.state == "Edit", "EDIT edits it")
    d.shot("noteicons-edit")
    e:onClose()
    d.wait(1)

    -- A long press: the menu beside the icon
    n = icons()[1]
    d.hold(centre(n.frame))
    d.wait(1)
    local m = top()
    d.check(
        m.name == "pbui_choice" and m.beside and m.popup.x > n.frame.x + n.frame.w,
        "a long press: the menu beside the icon"
    )
    local texts = {}
    for _index, ch in ipairs(m.choices) do
        table.insert(texts, ch.text)
    end
    d.check(table.concat(texts, "|") == table.concat({
        _("View comment"),
        _("Edit comment"),
        _("Delete comment"),
        _("Edit borders"),
        _("Delete note"),
    }, "|"), "its items: " .. table.concat(texts, "|"))
    d.shot("noteicons-menu")
    -- Delete comment: the highlight stays, its icon goes
    local before = #ui.annotation.annotations
    local item3 = m:itemRect(3)
    d.tap(item3.x + 100, item3.y + item3.h / 2)
    d.wait(1.5)
    d.check(
        #ui.annotation.annotations == before and #icons() == 0,
        "Delete comment: the mark stays, no icon"
    )

    -- A dictionary note, its translation and context: the translation icon; its tap shows
    -- the translation alone; EDIT edits that alone; DELETE removes it, the rest still a
    -- dictionary note (the `stock-dict-note-deleted` capture), KOReader's note the context
    local DictNote = require("pbui/dict/dictnote")
    local context = DictNote.context("before the", "word", "after it")
    local full = DictNote.text({ { text = "a definition" } }, context)
    mark(500, 1200, full)
    local item
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.note == full then item = a end
    end
    item.pbui_dict = { senses = { { text = "a definition" } }, context = context, note = full }
    UIManager:setDirty("all", "ui")
    d.wait(1)
    n = icons()[1]
    d.check(n and n.kind == "translation", "a dictionary note's icon")
    -- Its long press with a translation (`dict-note-icon-hold-full`)
    d.hold(centre(n.frame))
    d.wait(1)
    m = top()
    texts = {}
    for _index, ch in ipairs(m.choices) do
        table.insert(texts, ch.text)
    end
    d.check(table.concat(texts, "|") == table.concat({
        _("Edit saved translation"),
        _("Edit context"),
        _("Delete context"),
        _("Delete note"),
    }, "|"), "its menu with a translation: " .. table.concat(texts, "|"))
    m:onClose()
    d.wait(1)
    n = icons()[1]
    d.tap(centre(n.frame))
    d.wait(1)
    c = top()
    d.check(
        c.state == "ViewTranslation" and c.input:getText() == "a definition",
        "its tap: Saved translation, the translation alone: " .. tostring(c.input:getText())
    )
    d.shot("noteicons-translation")
    -- EDIT, then SAVE: the translation changed, the context kept
    r = c:abs(c.right_rel)
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1.2)
    e = find("pbui_comment_dialog")
    d.check(
        e and e.input:getText() == "a definition" and e:title() == _("Edit saved translation"),
        "EDIT: the translation alone, Edit saved translation"
    )
    -- Its left button is CANCEL (NotesViewComment.qml's EditTranslation): it closes the dialog
    -- and keeps the translation
    local note_before = item.note
    local l = e:abs(e.left_rel)
    d.tap(l.x + l.w / 2, l.y + l.h / 2)
    d.wait(1.2)
    d.check(
        not find("pbui_comment_dialog") and item.note == note_before and DictNote.is(item),
        "EditTranslation's CANCEL: closed, the translation kept"
    )
    n = icons()[1]
    d.tap(centre(n.frame))
    d.wait(1)
    c = top()
    r = c:abs(c.right_rel)
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1.2)
    e = find("pbui_comment_dialog")
    e.input:setText("a new definition")
    d.wait(0.3)
    r = e:abs(e.right_rel)
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1.5)
    local saved = DictNote.text({ { text = "a new definition" } }, context)
    d.check(item.note == saved and DictNote.is(item), "saved: the new translation and the context")
    -- DELETE from the view: the context stays, still a dictionary note
    n = icons()[1]
    d.tap(centre(n.frame))
    d.wait(1)
    c = top()
    l = c:abs(c.left_rel)
    d.tap(l.x + l.w / 2, l.y + l.h / 2)
    d.wait(1.5)
    d.check(
        item.pbui_dict.senses == nil
            and item.note == DictNote.text(nil, context)
            and DictNote.is(item)
            and #icons() == 1
            and icons()[1].kind == "translation",
        "DELETE: the translation gone, the context kept, still a dictionary note: "
            .. tostring(item.note)
    )

    -- Its long press, now without a translation: Edit context, Delete context, Delete note
    n = icons()[1]
    d.hold(centre(n.frame))
    d.wait(1)
    m = top()
    texts = {}
    for _index, ch in ipairs(m.choices) do
        table.insert(texts, ch.text)
    end
    d.check(
        table.concat(texts, "|")
            == table.concat({ _("Edit context"), _("Delete context"), _("Delete note") }, "|"),
        "its menu: " .. table.concat(texts, "|")
    )
    d.shot("noteicons-dict-menu")
    local item1 = m:itemRect(1)
    d.tap(item1.x + 100, item1.y + item1.h / 2)
    d.wait(1.2)
    e = find("pbui_comment_dialog")
    d.check(
        e and e.input:getText() == "before the word after it" and e:title() == _("Edit context"),
        "Edit context: the context as text: " .. tostring(e and e.input:getText())
    )
    e.input:setText("now the word sits here")
    d.wait(0.3)
    r = e:abs(e.right_rel)
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1.5)
    local cx2 = item.pbui_dict.context
    d.check(
        cx2
            and cx2.before == "now the "
            and cx2.word == "word"
            and cx2.after == " sits here"
            and DictNote.is(item),
        "saved, the word still marked in it"
    )
    -- With the firmware's prompts (Streamline interactions off): its Delete note asks
    -- (`dict-icon-delete-note`; every Delete note does), CANCEL keeps it
    d.withPrompts(function()
        local function choose(i)
            n = icons()[1]
            d.hold(centre(n.frame))
            d.wait(1)
            local it = top():itemRect(i)
            d.tap(it.x + 100, it.y + it.h / 2)
            d.wait(1.2)
            return top()
        end
        local q = choose(3)
        d.check(
            q.name == "pbui_question"
                and q.text == _("Delete note, are you sure?")
                and q.cells[1].label == _("Cancel")
                and q.cells[2].label == _("OK"),
            "Delete note: asked, CANCEL | OK"
        )
        d.shot("noteicons-delete-note-question")
        d.button(q, 1, 1.5)
        d.check(Annotations.indexOf(hl, item) ~= nil, "CANCEL: the note kept")
        -- Delete context asks too (`dict-icon-delete-context`); CANCEL keeps it, OK deletes it:
        -- neither part left, so the note goes (user, 2026-11-30)
        q = choose(2)
        d.check(
            q.name == "pbui_question" and q.text == _("Are you sure you want to delete context?"),
            "Delete context: asked"
        )
        d.button(q, 1, 1.5)
        d.check(item.pbui_dict.context ~= nil, "CANCEL: the context kept")
        q = choose(2)
        d.button(q, 2, 1.5)
        d.check(
            Annotations.indexOf(hl, item) == nil and #icons() == 0,
            "OK, no translation left: the note deleted, its icon gone"
        )
    end)

    -- Note mode: the icon still at the screen's edge, its tap the same
    mark(500, 1200, "in note mode")
    NoteMode.enter(ui, {})
    d.wait(1.5)
    local help = top()
    if help.name ~= "pbui_note_mode" and help.onClose then
        help:onClose()
        d.wait(1)
    end
    n = icons()[1]
    d.check(n and n.frame.x == 0, "in note mode: the icon at the screen's edge")
    d.shot("noteicons-notemode")
    d.tap(centre(n.frame))
    d.wait(1)
    d.check(top().state == "View", "in note mode: its tap shows it")
    top():onClose()
    d.wait(0.5)
    NoteMode.exit(ui)
    d.wait(1)
end
