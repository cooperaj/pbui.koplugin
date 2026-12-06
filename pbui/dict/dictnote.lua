--[[--
A dictionary note: a word saved from the dictionary panel's marker (dictionary.lua), as a
KOReader highlight whose note is made of the firmware's parts:

- the translation: the senses saved (each `{ pos = part of speech, text = ... }`); an
  edited translation is one sense of free text;
- the context: the text around the word, `{ before, word, after }`, flowing as one
  paragraph, the word marked where it is.

The parts are kept in the highlight's `pbui_dict` (with the dictionary's name, and the note
as they made it), and KOReader's note is always the text they make (DictNote.text), so
without the plugin KOReader shows what's there. Changed elsewhere (KOReader's own note
editor), the note no longer matches and it's a plain comment (DictNote.is).

Each part is edited or deleted on its own (the margin icon's Saved translation and its
long press, notekinds.lua; the `dict-note-icon-tap`, `dict-note-icon-hold` and
`stock-dict-note-deleted` captures). With both parts gone the note is deleted: the firmware
keeps the word, but all it offers then is the word's audio, which KOReader hasn't (user,
2026-11-30).
]]

local util = require("util")

local Annotations = require("pbui/notes/annotations")
local DictText = require("pbui/dict/dicttext")

local DictNote = {}

--- The text around the word, flowing as one paragraph: line breaks and runs of spaces
--- become single spaces, one each side of the word
function DictNote.context(before, word, after)
    before = DictText.oneLine(before)
    after = DictText.oneLine(after)
    return {
        before = before ~= "" and before .. " " or "",
        word = DictText.oneLine(word),
        after = after ~= "" and " " .. after or "",
    }
end

--- The note's text the parts make: the senses (each under its part of speech) and the
--- context in quotes; nil with neither
function DictNote.text(senses, context)
    local parts = {}
    for _index, s in ipairs(senses or {}) do
        table.insert(parts, s.pos and (s.pos .. ": " .. s.text) or s.text)
    end
    if context then
        table.insert(parts, "“…" .. context.before .. context.word .. context.after .. "…”")
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "\n\n")
end

--- Whether a highlight is a dictionary note: its parts, and KOReader's note still the text
--- they make
function DictNote.is(item)
    local d = item and item.pbui_dict
    return d ~= nil and d.note == item.note
end

local function samePos(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    return a.page == b.page and a.x == b.x and a.y == b.y
end

--- The dictionary note over exactly these words (pos0 to pos1), if there is one
function DictNote.at(ui, pos0, pos1)
    if not (pos0 and ui.annotation) then return nil end
    for _index, a in ipairs(ui.annotation.annotations) do
        if a.pbui_dict and samePos(a.pos0, pos0) and samePos(a.pos1, pos1) then return a end
    end
end

--- The dictionary note on KOReader's current selection, if there is one
function DictNote.onSelection(ui)
    local sel = ui.highlight and ui.highlight.selected_text
    return sel and DictNote.at(ui, sel.pos0, sel.pos1)
end

--- What the dictionary panel opens on: the highlight it was opened from (the selection
--- popup's dictionary sets ui.pbui.state.lookup_item; taken once), and the dictionary note there:
--- that highlight if it is one, else one over its words (beside its comment) or over
--- KOReader's current selection. Either may be nil.
function DictNote.forPanel(ui)
    local highlight = ui.highlight
    local item = highlight and ui.pbui.state.lookup_item
    if highlight then ui.pbui.state.lookup_item = nil end
    if not (item and Annotations.indexOf(highlight, item)) then item = nil end
    if item and DictNote.is(item) then return item, item end
    if item then return item, DictNote.at(ui, item.pos0, item.pos1) end
    return nil, DictNote.onSelection(ui)
end

local convert

--- The dictionary panel's marker's save: a note of these parts on what the panel is on
--- (source: the highlight it was opened from, else KOReader's current selection). A plain
--- highlight becomes the note; one with a comment keeps it, and the note is a second one
--- over the same words (the firmware's: two notes, two margin icons). parts: dict (the
--- dictionary's name), senses, context_words (how many words of the text around it, nil
--- for none). Returns the note.
function DictNote.saveFor(highlight, source, parts)
    local own = highlight.selected_text
    if source then Annotations.selectAgain(highlight, source) end
    local context
    if parts.context_words then
        local before, after = highlight:getSelectedWordContext(parts.context_words)
        if before or after then
            context = DictNote.context(before, highlight.selected_text.text, after)
        end
    end
    local note
    if source and not Annotations.hasComment(source) then
        note = convert(highlight, source, parts.dict, parts.senses, context)
    else
        note = DictNote.save(highlight, parts.dict, parts.senses, context)
    end
    if source then highlight.selected_text = own end
    return note
end

--- Saves KOReader's current selection as a dictionary note of these parts (dict: the
--- dictionary's name); the selection stays, as the panel stays open on it. Returns it.
function DictNote.save(highlight, dict, senses, context)
    local note = DictNote.text(senses, context)
    return Annotations.saveSelection(highlight, highlight.selected_text, {
        note = note,
        -- The word as looked up, not stretched to the sentence's punctuation
        extend = false,
        keep = true,
        fields = { pbui_dict = { dict = dict, senses = senses, context = context, note = note } },
    })
end

--- An existing highlight made a dictionary note of these parts, in place (its colour and
--- place kept), as the panel's marker does when opened from the highlight's popup. Returns it.
function convert(hl, item, dict, senses, context)
    local note = DictNote.text(senses, context)
    item.pbui_dict = { dict = dict, senses = senses, context = context, note = note }
    Annotations.setComment(hl, item, note)
    return item
end

-- KOReader's note made again from the parts; with neither left, the note is deleted
local function rebuild(hl, item)
    local d = item.pbui_dict
    if not d.senses and not d.context then return Annotations.delete(hl, item) end
    d.note = DictNote.text(d.senses, d.context)
    Annotations.setComment(hl, item, d.note)
end

--- The translation as text ("" without one)
function DictNote.translation(item)
    local d = item.pbui_dict
    return d and DictNote.text(d.senses, nil) or ""
end

--- The translation set to text (nil or blank: removed)
function DictNote.setTranslation(hl, item, text)
    local d = item.pbui_dict
    if not d then return end
    d.senses = (text and text:match("%S")) and { { text = text } } or nil
    rebuild(hl, item)
end

--- The context as plain text ("" without one)
function DictNote.contextText(item)
    local c = item.pbui_dict and item.pbui_dict.context
    if not c then return "" end
    return util.trim(c.before .. c.word .. c.after)
end

--- The context set to text (nil or blank: removed), the word marked where it still is in it
function DictNote.setContext(highlight, item, text)
    local dict_entry = item.pbui_dict
    if not dict_entry then return end
    if text and text:match("%S") then
        local word = dict_entry.context and dict_entry.context.word or DictText.oneLine(item.text)
        local i, j
        if word ~= "" then
            i, j = text:find(word, 1, true)
        end
        if i then
            dict_entry.context = DictNote.context(text:sub(1, i - 1), word, text:sub(j + 1))
        else
            dict_entry.context = { before = DictText.oneLine(text), word = "", after = "" }
        end
    else
        dict_entry.context = nil
    end
    rebuild(highlight, item)
end

return DictNote
