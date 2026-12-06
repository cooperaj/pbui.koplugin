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

The marker saves a dictionary note (dictnote.lua: its parts, how they're edited and
deleted, what the panel is on and whether a highlight becomes the note or gets one beside
it: DictNote.forPanel, saveFor); the definition is made text by dicttext.lua. This module
keeps the panel and its buttons.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local C_ = _.pgettext
local Screen = Device.screen

local Annotations = require("pbui/notes/annotations")
local Choice = require("pbui/widgets/choice")
local DefSelect = require("pbui/dict/defselect")
local DictMode = require("pbui/dict/dictmode")
local DictNote = require("pbui/dict/dictnote")
local DictPanel = require("pbui/dict/dictpanel")
local DictText = require("pbui/dict/dicttext")
local Gcide = require("pbui/dict/gcide")
local Patch = require("pbui/base/patch")
local PbMessage = require("pbui/widgets/pbmessage")
local Selection = require("pbui/notes/selection")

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

-- Saves the word as a dictionary note, with what ···'s "Save as a note" says
local function save(ui, panel, senses)
    local hl = ui.highlight
    local mode = Dictionary.noteMode()
    -- On what the panel's on (DictNote.saveFor: a plain highlight becomes the note, one
    -- with a comment gets a second note beside it)
    if mode == "word" or mode == "context" then senses = nil end
    local r = panel:result()
    panel.note = DictNote.saveFor(hl, panel.source, {
        dict = r and r.dict,
        senses = senses,
        -- The text around the word, as KOReader gives it around a selection
        context_words = (mode == "context" or mode == "all") and CONTEXT_WORDS or nil,
    })
    panel:setHasNote(true)
    -- The firmware's message (Dictionary.qml's saveNote): the word in bold, for 4 seconds
    local before, after =
        _("Translation for %1 has been saved to your Notes"):match("^(.-)%%1(.*)$")
    PbMessage.info {
        parts = { { text = before }, { text = panel.word, bold = true }, { text = after } },
        icon = "done",
        timeout = 4,
        skippable = true,
    }
end

local function marker(ui, panel)
    local hl = ui.highlight
    if panel.has_note then
        -- The firmware's (Dictionary.qml's deleteNoteConfirmationDialog): CANCEL | OK
        PbMessage.confirm {
            text = _("Are you sure you want to delete the note?"),
            skippable = true,
            on_ok = function()
                local note = panel.note or DictNote.onSelection(ui)
                if note then Annotations.delete(hl, note) end
                if note == panel.source then panel.source = nil end
                panel.note = nil
                panel:setHasNote(false)
            end,
        }
        return
    end
    -- Nothing to save to: nothing happens, as the firmware's (no message)
    if not (hl and (hl.selected_text and hl.selected_text.pos0 or panel.source)) then return end
    local result = panel:result()
    local mode = Dictionary.noteMode()
    local wants_definition = result and (mode == "definition" or mode == "all")
    if not wants_definition then return save(ui, panel, nil) end
    local groups = Gcide.parse(result)
    if groups and Gcide.count(groups) > 1 then
        DefSelect:new({
            word = panel.word,
            groups = groups,
            boxes = panel.boxes,
            on_done = function(senses)
                save(ui, panel, senses)
            end,
        }):show()
    elseif groups then
        save(ui, panel, { { pos = groups[1].pos, text = groups[1].senses[1] } })
    else
        save(ui, panel, { { text = DictText.definition(result) } })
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
    Choice:new({
        choices = choices,
        center = panel.at_top and Geom:new {
            x = 0,
            y = panel.panel.y + panel.panel.h,
            w = Screen:getWidth(),
            h = Screen:getHeight() - panel.panel.h,
        } or Geom:new { x = 0, y = 0, w = Screen:getWidth(), h = panel.panel.y },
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
            -- Shown at once, without a message, as the firmware's
            panel:showResult(index or 0)
        end,
    }):show()
end

local function more(ui, panel)
    local word = panel.word
    local mode = Dictionary.noteMode()
    local note_choices = {}
    for _, m in ipairs(Dictionary.NOTE_MODES) do
        table.insert(note_choices, {
            text = m[2],
            checked = m[1] == mode,
            callback = function()
                G_reader_settings:saveSetting(NOTE_SETTING, m[1])
            end,
        })
    end
    local extras = {
        {
            text = _("Wikipedia"),
            callback = function()
                panel:onClose()
                ui:handleEvent(Event:new("LookupWikipedia", word))
            end,
        },
        {
            text = _("Translate"),
            callback = function()
                require("ui/translator"):showTranslation(word, true)
            end,
        },
        {
            text = _("Search"),
            callback = function()
                panel:onClose()
                ui.search:searchText(word)
            end,
        },
    }
    if Device:hasClipboard() then
        table.insert(extras, {
            text = C_("Text", "Copy"),
            callback = function()
                Device.input.setClipboardText(word)
                PbMessage.info {
                    text = _("Selection copied to clipboard."),
                    icon = "done",
                    skippable = true,
                }
            end,
        })
    end
    Choice:new({
        choices = {
            {
                text = _("Font size of the definition"),
                icon = "font_size",
                callback = function()
                    panel:setFontMode(true)
                end,
            },
            { text = _("Save as a note"), icon = "marker_settings", sublist = note_choices },
            { text = _("More"), icon = "more", sublist = extras, plain_sublist = true },
        },
        center = panel.panel,
    }):show()
end

--- Shows a lookup in the panel. Returns it.
function Dictionary.show(ui, word, results, boxes, opts)
    opts = opts or {}
    -- A selection over several lines comes with its line breaks: the header has one line
    word = DictText.oneLine(word)
    local hl = ui.highlight
    local source, note = DictNote.forPanel(ui)
    local panel
    panel = DictPanel:new {
        word = word,
        results = results,
        boxes = boxes,
        source = source,
        note = note,
        has_note = note ~= nil,
        mode = opts.mode,
        pinned = opts.pinned,
        on_page_tap = opts.on_page_tap,
        on_page_gesture = opts.on_page_gesture,
        on_action = function(action, b)
            if action == "marker" then
                marker(ui, panel)
            elseif action == "choose" then
                chooseDictionary(ui, panel)
            elseif action == "more" then
                more(ui, panel)
            elseif opts.on_action then
                opts.on_action(action, panel, b)
            end
        end,
        on_close = function()
            if hl then
                hl.ui.pbui.state.dict = nil
                if hl.hold_pos or hl.selected_text then hl:clear() end
            end
            if opts.on_close then opts.on_close() end
        end,
    }
    -- The panel underlines the word: the selection's own marks stand aside, and the page
    -- under them is painted again (nothing else would: a lookup can take a moment)
    if hl then
        local marks = Selection.marksRegion(hl)
        hl.ui.pbui.state.dict = panel
        if marks then
            UIManager:setDirty(hl.dialog, function()
                return "ui", marks
            end)
        end
    end
    panel:show()
    return panel
end

--- Hooks the reader's ReaderDictionary
function Dictionary.install(ui)
    local dict = ui.dictionary
    if not dict then return end
    Patch.wrap(
        dict,
        "showDict",
        function(original, d, word, results, boxes, link, dict_close_callback)
            if d.is_wiki or not results or not results[1] then
                return original(d, word, results, boxes, link, dict_close_callback)
            end
            d:dismissLookupInfo()
            local found = not results[1].no_result
            local reader = d.ui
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
                on_action = m and function(action, p)
                    DictMode.onAction(reader, action, p)
                end,
                on_page_tap = m and function(ges)
                    DictMode.onPageTap(reader, ges)
                end,
                on_page_gesture = m and function(ges)
                    DictMode.onPageGesture(reader, ges)
                end,
            })
            if m then m.panel = panel end
        end
    )
end

return Dictionary
