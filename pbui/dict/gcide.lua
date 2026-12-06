--[[--
The parts of a GCIDE definition (GNU Collaborative International Dictionary of English, in
KOReader's StarDict build), so its senses can be chosen one by one for a note, as the
firmware's own dictionaries let you (TranslationSelectionPanel.qml).

KOReader's GCIDE gives each word one block of HTML: a paragraph per entry, which starts with
the headword in blue bold and its part of speech in red italics ("v. i.", "n.", "a."),
then its etymology in brackets; its senses numbered in bold ("<b>1.</b>"), the first in the
entry's paragraph, the rest in paragraphs of their own; quotations and other notes in
paragraphs between them. Other dictionaries are laid out their own way, so only GCIDE's
definitions are taken apart; Gcide.parse() returns nil for anything else.
]]

local _ = require("gettext")
local util = require("util")

local Gcide = {}

-- Its part-of-speech abbreviations, as the firmware's headings name them
local POS = {
    ["n."] = _("Noun"),
    ["v."] = _("Verb"),
    ["v. t."] = _("Verb"),
    ["v. i."] = _("Verb"),
    ["a."] = _("Adjective"),
    ["adj."] = _("Adjective"),
    ["adv."] = _("Adverb"),
    ["prep."] = _("Preposition"),
    ["conj."] = _("Conjunction"),
    ["interj."] = _("Interjection"),
    ["pron."] = _("Pronoun"),
    ["p. p."] = _("Participle"),
    ["p. a."] = _("Participle"),
    ["p. pr."] = _("Participle"),
    ["prop. n."] = _("Proper noun"),
}

--- Whether a lookup result is GCIDE's.
function Gcide.is(result)
    local name = result and result.dict or ""
    return name:find("GNU Collaborative International Dictionary", 1, true) ~= nil
        or name:upper():find("GCIDE", 1, true) ~= nil
end

local function plain(html)
    -- Citations ("Shak.") are the quotations' and the senses' sources: left out
    html = html:gsub("<small>.-</small>", "")
    local text = util.htmlToPlainText(html)
    text = text:gsub("%s+", " ")
    return util.trim(text)
end

-- An entry's paragraph: its part of speech (the first red italics), and what follows it
local function entryStart(paragraph)
    if not paragraph:match('^%s*<b style="color: #00b">') then return nil end
    local abbr, rest = paragraph:match('<i style="color: #a00">(.-)</i>(.*)$')
    if not abbr then return nil end
    abbr = util.trim(abbr)
    return POS[abbr] or abbr, rest
end

-- The numbered senses in a piece of HTML: those after each "<b>N.</b>"; nil if none
local function numbered(html)
    local senses = {}
    local starts = {}
    local pos = 1
    while true do
        local s, e = html:find("<b>%d+%.</b>", pos)
        if not s then break end
        table.insert(starts, { s, e })
        pos = e + 1
    end
    if #starts == 0 then return nil end
    for i, st in ipairs(starts) do
        local stop = starts[i + 1] and starts[i + 1][1] - 1 or #html
        local text = plain(html:sub(st[2] + 1, stop))
        if text ~= "" then table.insert(senses, text) end
    end
    return senses
end

--- The definition's senses under their parts of speech, in the order they come:
--- { { pos = "Verb", senses = { "To become fulled...", ... } }, ... }. Nil when it isn't
--- GCIDE's, or isn't laid out as GCIDE's are.
function Gcide.parse(result)
    if not (Gcide.is(result) and result.definition) then return nil end
    local groups, by_pos = {}, {}
    local current
    local function add(text)
        if current and text and text ~= "" then table.insert(current.senses, text) end
    end
    for paragraph in result.definition:gmatch("<p>(.-)</p>") do
        local pos, rest = entryStart(paragraph)
        if pos then
            current = by_pos[pos]
            if not current then
                current = { pos = pos, senses = {} }
                by_pos[pos] = current
                table.insert(groups, current)
            end
            local senses = numbered(rest)
            if senses then
                for _index, s in ipairs(senses) do
                    add(s)
                end
            else
                -- One sense: what follows, without its forms and etymology in brackets
                local text = plain((rest:gsub("%b[]", "")))
                text = text:gsub("^[%s%.,;:]+", "")
                add(text)
            end
        elseif current and paragraph:match("^%s*<b>%d+%.</b>") then
            for _index, s in ipairs(numbered(paragraph) or {}) do
                add(s)
            end
        end
        -- Anything else (quotations, usage notes, compounds, synonyms) isn't a sense
    end
    -- Parts of speech with no senses found are left out
    local out = {}
    for _index, g in ipairs(groups) do
        if #g.senses > 0 then table.insert(out, g) end
    end
    if #out == 0 then return nil end
    return out
end

--- How many senses there are in all.
function Gcide.count(groups)
    local n = 0
    for _index, g in ipairs(groups or {}) do
        n = n + #g.senses
    end
    return n
end

return Gcide
