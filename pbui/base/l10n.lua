--[[--
pbui's translations: its own catalog, l10n/<lang>/pbui.mo, in front of KOReader's.

pbui's modules take `_` from here rather than from KOReader's gettext:

    local _ = require("pbui/base/l10n")
    local C_ = _.pgettext
    local N_ = _.ngettext

A string is looked up in pbui's catalog first, then in KOReader's. pbui's catalog holds
the stock reader's wording (seeded from the firmware's language files by
scripts/l10n-seed.py), so pbui reads as the stock reader does even where KOReader
translates the same English differently; KOReader's translation covers the rest, and the
languages the firmware lacks. KOReader's own catalog, and so its own menus, are never
changed.

The catalog is read with KOReader's own GetText.loadMO, pointed for the moment at tables
of pbui's. main.lua loads it before requiring pbui's modules, as some of them translate
as they load. The .mo files are built from l10n/<lang>/pbui.po by scripts/l10n.sh.
]]

local GetText = require("gettext")
local logger = require("logger")

local L10n = {
    -- pbui's catalog, as GetText keeps KOReader's: msgid → text, or for a plural
    -- msgid → { [n] = text }
    translation = {},
    -- msgctxt → (msgid → text)
    context = {},
    -- Whether load has run: _meta.lua loads the catalog itself when it's run alone
    loaded = false,
}

-- The plugin's folder, two up from this file
local function pluginDir()
    local source = debug.getinfo(1, "S").source
    return source:match("^@(.*)/pbui/base/[^/]*$") or "."
end

--- The catalog for a language: <dir>/<lang>/pbui.mo, or the language without its region
-- (pt_BR → pt). nil if neither is there.
function L10n.catalog(dir, lang)
    local candidates = { lang }
    local base = lang:match("^(%a+)_")
    if base then table.insert(candidates, base) end
    for _index, l in ipairs(candidates) do
        local file = dir .. "/" .. l .. "/pbui.mo"
        local f = io.open(file, "rb")
        if f then
            f:close()
            return file
        end
    end
end

--- Loads pbui's catalog for KOReader's language, in place of any loaded before. dir and
-- lang are for the tests: the plugin's l10n folder and KOReader's language by default.
-- Returns the file loaded, or nil (and pbui's catalog is then empty).
function L10n.load(dir, lang)
    L10n.translation, L10n.context = {}, {}
    L10n.loaded = true
    dir = dir or pluginDir() .. "/l10n"
    lang = lang or GetText.current_lang
    if not lang or lang == "C" then return end
    local file = L10n.catalog(dir, lang)
    if not file then return end

    -- loadMO adds to GetText's tables: give it pbui's for the moment. KOReader's plural
    -- rule, which loadMO sets from the catalog's header, is KOReader's to keep
    local translation, context, plural = GetText.translation, GetText.context, GetText.getPlural
    GetText.translation, GetText.context = {}, {}
    -- One it can't read (no plural rule makes loadMO throw) mustn't stop pbui loading
    local done, result = pcall(GetText.loadMO, file)
    local loaded = { translation = GetText.translation, context = GetText.context }
    GetText.translation, GetText.context, GetText.getPlural = translation, context, plural
    if not (done and result) then
        logger.warn("pbui: couldn't load", file, not done and result or "")
        return
    end
    L10n.translation, L10n.context = loaded.translation, loaded.context
    logger.dbg("pbui: translations from", file)
    return file
end

--- @treturn string msgid in pbui's catalog, or else KOReader's
function L10n.gettext(msgid)
    local text = L10n.translation[msgid]
    if type(text) == "string" then return text end
    return GetText(msgid)
end

--- @treturn string msgid in context msgctxt, from pbui's catalog or else KOReader's
function L10n.pgettext(msgctxt, msgid)
    local texts = L10n.context[msgctxt]
    local text = texts and texts[msgid]
    if type(text) == "string" then return text end
    return GetText.pgettext(msgctxt, msgid)
end

--- @treturn string the singular or plural form for n, from pbui's catalog or else KOReader's
function L10n.ngettext(msgid, msgid_plural, n)
    local forms = L10n.translation[msgid]
    local text = type(forms) == "table" and forms[GetText.getPlural(n)]
    if text and text ~= "" then return text end
    return GetText.ngettext(msgid, msgid_plural, n)
end

--- @treturn string the form for n in context msgctxt, from pbui's catalog or else KOReader's
function L10n.npgettext(msgctxt, msgid, msgid_plural, n)
    local texts = L10n.context[msgctxt]
    local forms = texts and texts[msgid]
    local text = type(forms) == "table" and forms[GetText.getPlural(n)]
    if text and text ~= "" then return text end
    return GetText.npgettext(msgctxt, msgid, msgid_plural, n)
end

return setmetatable(L10n, {
    __call = function(_self, msgid)
        return L10n.gettext(msgid)
    end,
})
