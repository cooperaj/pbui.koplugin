--[[--
Dictionary lookups shown in the firmware's panel (dictpanel.lua) instead of KOReader's quick
lookup window. Wikipedia keeps KOReader's window, as do KOReader's offers when nothing is
found (fuzzy search, presets); a lookup that still finds nothing shows the panel's
"No results found".

The panel's buttons, as the firmware's (Dictionary.qml, DictionaryMain.qml), through
KOReader:
- the firmware's pencil (and a tap on the word) opens a list of the dictionary's lexemes;
  KOReader's dictionaries have nothing like it, so it's left out;
- marker: save the word to the notes, as a highlight whose note is what ···'s "Save as a
  note" says (the definition, the text around the word, both or neither). For GCIDE the
  definition's senses can be chosen (defselect.lua, gcide.lua); for other dictionaries the
  whole definition is saved. When the word has such a note already, the marker removes it.
- choose dictionary: the dictionaries KOReader looks words up in; the one chosen becomes
  the book's preferred dictionary (KOReader's), and its definition is shown;
- ···: the definition's font size, what a note saves, and More: Wikipedia, Translate,
  Search (in the book) and Copy.

A dictionary note keeps its parts in the highlight's `pbui_dict` field too: the dictionary,
the senses saved, the text around the word, and the note as written. The notes tab shows
them as the firmware's notes do while the note is still as written (notes.lua).

Its parts are the firmware's: the translation (the senses) and the context. The margin
icon's Saved translation (noteicons.lua) shows and edits the translation alone; DELETE
removes it and the rest stays a dictionary note (the `stock-dict-note-deleted` capture:
the word and its context). KOReader's note is always the text the parts make
(Dictionary.noteText), kept with them, so without the plugin KOReader shows what's left.
An edited translation is one sense of free text. Its icon's long press (the
`dict-note-icon-hold` capture) edits or deletes each part (Edit context, the firmware's
EditContext): an edited context keeps the word marked where it still is in it.
With both parts gone the note is deleted (the firmware keeps the word, for its audio).
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")
local C_ = _.pgettext
local T = require("ffi/util").template
local Screen = Device.screen

local Choice = require("pbui/choice")
local DefSelect = require("pbui/defselect")
local DictPanel = require("pbui/dictpanel")
local Gcide = require("pbui/gcide")

local Dictionary = {}

-- What a note saves (DictionaryMorePopup.qml's "Save translation as a note")
local NOTE_SETTING = "pbui_dict_note"
Dictionary.NOTE_MODES = {
    { "word", _("Word only") },
    { "definition", _("Word and definition") },
    { "context", _("Word and context") },
    { "all", _("Word, definition and context") },
}
local CONTEXT_WORDS = 8 -- either side of the word

function Dictionary.noteMode()
    return G_reader_settings:readSetting(NOTE_SETTING) or "all"
end

-- Block elements KOReader's htmlToPlainText would run together (it breaks lines only at
-- <br> and <p>)
local BLOCKS = { "div", "li", "ol", "ul", "dl", "dt", "dd", "tr", "table", "blockquote",
                 "h1", "h2", "h3", "h4", "h5", "h6" }

--- A dictionary's HTML definition as text, a line for each block, as the panel shows it:
--- KOReader's htmlToPlainText, the blocks first made <br>s, an ordered list's items
--- numbered ("1. ") and others bulleted ("• ") (WikDict's translations are an <ol> of <div>s)
function Dictionary.htmlText(html)
    -- The source's own line breaks are spaces, as in any HTML
    html = html:gsub("%s*\n%s*", " ")
    html = html:gsub("<%s*[oO][lL]%f[^%w][^>]*>(.-)<%s*/%s*[oO][lL]%s*>", function(list)
        local n = 0
        return "<br>" .. list:gsub("<%s*[lL][iI]%f[^%w][^>]*>", function()
            n = n + 1
            return "<br>" .. n .. ". "
        end) .. "<br>"
    end)
    html = html:gsub("<%s*[lL][iI]%f[^%w][^>]*>", "<br>• ")
    for _, tag in ipairs(BLOCKS) do
        for _, t in ipairs({ tag, tag:upper() }) do
            html = html:gsub("<%s*/?%s*" .. t .. "%f[^%w][^>]*>", "<br>")
        end
    end
    local text = util.htmlToPlainText(html)
    -- One line break between blocks, however many closed there
    text = text:gsub("[ \t]*\n[%s]*", "\n")
    -- An item's number or bullet with its text, when the item's text is a block of its own
    text = ("\n" .. text):gsub("(\n%d+%.)\n", "%1 "):gsub("(\n•)\n", "%1 ")
    return util.trim(text)
end

local function plain(result)
    if not result then return "" end
    local text = result.definition or ""
    if result.is_html then return Dictionary.htmlText(text) end
    return util.trim(text)
end

--- Text on one line: runs of spaces and line breaks become a space.
function Dictionary.oneLine(text)
    return ((text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- Notes ----------------------------------------------------------------------------------

local function samePos(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    return a.page == b.page and a.x == b.x and a.y == b.y
end

--- The index of the dictionary note on the current selection, if there is one.
function Dictionary.noteIndex(ui)
    local hl = ui.highlight
    local sel = hl and hl.selected_text
    if not (sel and sel.pos0 and ui.annotation) then return nil end
    for i, a in ipairs(ui.annotation.annotations) do
        if a.pbui_dict and samePos(a.pos0, sel.pos0) and samePos(a.pos1, sel.pos1) then return i end
    end
end

--- The text around the word, flowing as one paragraph: line breaks and runs of spaces
--- become single spaces, one each side of the word.
function Dictionary.context(before, word, after)
    before = Dictionary.oneLine(before)
    after = Dictionary.oneLine(after)
    return {
        before = before ~= "" and before .. " " or "",
        word = Dictionary.oneLine(word),
        after = after ~= "" and " " .. after or "",
    }
end

-- The note's text: the senses (each under its part of speech) and the text around the word
function Dictionary.noteText(senses, context)
    local parts = {}
    for _, s in ipairs(senses or {}) do
        table.insert(parts, s.pos and (s.pos .. ": " .. s.text) or s.text)
    end
    if context then
        table.insert(parts, "“…" .. context.before .. context.word .. context.after .. "…”")
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "\n\n")
end

--- Whether a highlight is still a dictionary note: its parts, and KOReader's note still
--- the text they make (changed elsewhere, in KOReader's own editor, it's a plain note)
function Dictionary.isNote(item)
    local d = item and item.pbui_dict
    return d ~= nil and d.note == item.note
end

--- A dictionary note's translation part as text ("" without one)
function Dictionary.translationText(item)
    local d = item.pbui_dict
    return d and Dictionary.noteText(d.senses, nil) or ""
end

-- KOReader's note made again from a dictionary note's parts; with neither a translation
-- nor a context left, the note is deleted, highlight and all: the firmware keeps it, but
-- all it offers then is the word's audio, which KOReader hasn't (user, 2026-11-30)
local function updateParts(hl, item)
    local d = item.pbui_dict
    local Selection = require("pbui/selection")
    if not d.senses and not d.context then
        local i = Selection.indexOf(hl, item)
        if i then hl:deleteHighlight(i) end
        return
    end
    d.note = Dictionary.noteText(d.senses, d.context)
    Selection.setNote(hl, item, d.note)
end

--- A dictionary note's translation set to text (nil or blank: removed), and KOReader's note
--- made again from the parts
function Dictionary.setTranslation(hl, item, text)
    local d = item.pbui_dict
    if not d then return end
    d.senses = (text and text:match("%S")) and { { text = text } } or nil
    updateParts(hl, item)
end

--- A dictionary note's context as plain text ("" without one)
function Dictionary.contextText(item)
    local c = item.pbui_dict and item.pbui_dict.context
    if not c then return "" end
    return util.trim(c.before .. c.word .. c.after)
end

--- A dictionary note's context set to text (nil or blank: removed), the word marked where
--- it is in it, and KOReader's note made again from the parts
function Dictionary.setContext(hl, item, text)
    local d = item.pbui_dict
    if not d then return end
    if text and text:match("%S") then
        local word = d.context and d.context.word or Dictionary.oneLine(item.text)
        local i, j
        if word ~= "" then i, j = text:find(word, 1, true) end
        if i then
            d.context = Dictionary.context(text:sub(1, i - 1), word, text:sub(j + 1))
        else
            d.context = { before = Dictionary.oneLine(text), word = "", after = "" }
        end
    else
        d.context = nil
    end
    updateParts(hl, item)
end

local function save(ui, panel, senses)
    local hl = ui.highlight
    local mode = Dictionary.noteMode()
    local context
    if mode == "context" or mode == "all" then
        local before, after = hl:getSelectedWordContext(CONTEXT_WORDS)
        if before or after then
            context = Dictionary.context(before, hl.selected_text.text, after)
        end
    end
    if mode == "word" or mode == "context" then senses = nil end
    local note = Dictionary.noteText(senses, context)
    hl.selected_text.note = note
    local index = hl:saveHighlight()
    local item = index and ui.annotation.annotations[index]
    if item then
        local r = panel:result()
        item.pbui_dict = { dict = r and r.dict, senses = senses, context = context, note = note }
    end
    UIManager:setDirty(hl.dialog, "ui")
    panel:setHasNote(true)
    UIManager:show(InfoMessage:new{
        text = T(_("“%1” has been saved to your notes."), panel.word), timeout = 3,
    })
end

local function marker(ui, panel)
    local hl = ui.highlight
    if panel.has_note then
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = _("Delete this note?"),
            ok_text = _("Delete"),
            ok_callback = function()
                local index = Dictionary.noteIndex(ui)
                if index then hl:deleteHighlight(index) end
                panel:setHasNote(false)
            end,
        })
        return
    end
    if not (hl and hl.selected_text and hl.selected_text.pos0) then
        UIManager:show(InfoMessage:new{ text = _("Select a word in the book to save it to your notes."), timeout = 3 })
        return
    end
    local result = panel:result()
    local mode = Dictionary.noteMode()
    local wants_definition = result and (mode == "definition" or mode == "all")
    if not wants_definition then
        return save(ui, panel, nil)
    end
    local groups = Gcide.parse(result)
    if groups and Gcide.count(groups) > 1 then
        DefSelect:new{
            word = panel.word,
            groups = groups,
            boxes = panel.boxes,
            on_done = function(senses) save(ui, panel, senses) end,
        }:show()
    elseif groups then
        save(ui, panel, { { pos = groups[1].pos, text = groups[1].senses[1] } })
    else
        save(ui, panel, { { text = plain(result) } })
    end
end

-- Choose dictionary: KOReader's dictionaries, the one shown ticked; the one chosen becomes
-- the book's preferred dictionary
local function chooseDictionary(ui, panel)
    local dict = ui.dictionary
    local current = panel:result() and panel:result().dict
    local choices = {}
    for _, name in ipairs(dict.enabled_dict_names or {}) do
        table.insert(choices, { text = name, checked = name == current })
    end
    if #choices == 0 then return end
    Choice:new{
        choices = choices,
        center = panel.at_top and Geom:new{ x = 0, y = panel.panel.y + panel.panel.h, w = Screen:getWidth(), h = Screen:getHeight() - panel.panel.h }
            or Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = panel.panel.y },
        on_choose = function(i)
            local name = choices[i].text
            local preferred = { name }
            for _, p in ipairs(dict.preferred_dictionaries or {}) do
                if p ~= name then table.insert(preferred, p) end
            end
            dict.preferred_dictionaries = preferred
            ui.doc_settings:saveSetting("preferred_dictionaries", preferred)
            dict:updateSdcvDictNamesOptions()
            local index
            for j, r in ipairs(panel.results or {}) do
                if r.dict == name and not r.no_result then index = j end
            end
            panel:showResult(index or 0)
            UIManager:show(InfoMessage:new{ text = T(_("%1 was chosen"), name), timeout = 2 })
        end,
    }:show()
end

local function more(ui, panel)
    local word = panel.word
    local mode = Dictionary.noteMode()
    local note_choices = {}
    for _, m in ipairs(Dictionary.NOTE_MODES) do
        table.insert(note_choices, { text = m[2], checked = m[1] == mode, callback = function()
            G_reader_settings:saveSetting(NOTE_SETTING, m[1])
        end })
    end
    local extras = {
        { text = _("Wikipedia"), callback = function()
            panel:onClose()
            ui:handleEvent(Event:new("LookupWikipedia", word))
        end },
        { text = _("Translate"), callback = function()
            require("ui/translator"):showTranslation(word, true)
        end },
        { text = _("Search"), callback = function()
            panel:onClose()
            ui.search:searchText(word)
        end },
    }
    if Device:hasClipboard() then
        table.insert(extras, { text = C_("Text", "Copy"), callback = function()
            Device.input.setClipboardText(word)
            UIManager:show(InfoMessage:new{ text = _("Selection copied to clipboard."), timeout = 2 })
        end })
    end
    Choice:new{
        choices = {
            { text = _("Font size of the definition"), icon = "font_size", callback = function()
                panel:setFontMode(true)
            end },
            { text = _("Save as a note"), icon = "marker_settings", sublist = note_choices },
            { text = _("More"), icon = "more", sublist = extras, plain_sublist = true },
        },
        center = panel.panel,
    }:show()
end

--- Shows a lookup in the panel. Returns it.
function Dictionary.show(ui, word, results, boxes, opts)
    opts = opts or {}
    -- A selection over several lines comes with its line breaks: the header has one line
    word = Dictionary.oneLine(word)
    local hl = ui.highlight
    local panel
    panel = DictPanel:new{
        word = word,
        results = results,
        boxes = boxes,
        has_note = Dictionary.noteIndex(ui) ~= nil,
        mode = opts.mode,
        pinned = opts.pinned,
        on_page_tap = opts.on_page_tap,
        on_page_gesture = opts.on_page_gesture,
        on_action = function(action, b)
            if action == "marker" then marker(ui, panel)
            elseif action == "choose" then chooseDictionary(ui, panel)
            elseif action == "more" then more(ui, panel)
            elseif opts.on_action then opts.on_action(action, panel, b)
            end
        end,
        on_close = function()
            if hl then
                hl.pbui_dict = nil
                if hl.hold_pos or hl.selected_text then hl:clear() end
            end
            if opts.on_close then opts.on_close() end
        end,
    }
    -- The panel underlines the word: the selection's own marks stand aside, and the page
    -- under them is painted again (nothing else would: a lookup can take a moment)
    if hl then
        local marks = require("pbui/selection").marksRegion(hl)
        hl.pbui_dict = panel
        if marks then UIManager:setDirty(hl.dialog, function() return "ui", marks end) end
    end
    panel:show()
    return panel
end

--- Hooks the reader's ReaderDictionary
function Dictionary.install(ui)
    local dict = ui.dictionary
    if not dict or dict.pbui_dictionary then return end
    dict.pbui_dictionary = true
    local original_show = dict.showDict
    dict.showDict = function(d, word, results, boxes, link, dict_close_callback)
        if d.is_wiki or not results or not results[1] then
            return original_show(d, word, results, boxes, link, dict_close_callback)
        end
        d:dismissLookupInfo()
        local found = not results[1].no_result
        local reader = d.ui
        local DictMode = require("pbui/dictmode")
        local m = DictMode.state(reader)
        local panel
        panel = Dictionary.show(reader, word, found and results or nil, boxes, {
            on_close = function()
                if m and m.panel == panel then m.panel = nil end
                if dict_close_callback then dict_close_callback() end
            end,
            -- Dictionary mode's pin and exit, and the page beside the panel
            mode = m ~= nil,
            pinned = m and m.pinned,
            on_action = m and function(action, p) DictMode.onAction(reader, action, p) end,
            on_page_tap = m and function(ges) DictMode.onPageTap(reader, ges) end,
            on_page_gesture = m and function(ges) DictMode.onPageGesture(reader, ges) end,
        })
        if m then m.panel = panel end
    end
end

return Dictionary
