--[[--
pbui's translations: its own catalog, l10n/<lang>/pbui.mo, added to KOReader's gettext.

pbui's strings go through KOReader's `_()` like any other. KOReader's catalog translates
those it shares with KOReader; pbui's fills in the rest. It's loaded with KOReader's own
`GetText.loadMO`, which overwrites entries that are already there, so KOReader's
translations are put back afterwards: pbui never changes KOReader's own menus.

main.lua loads it before requiring pbui's modules, as some of them translate as they load.
The .mo files are built from l10n/<lang>/pbui.po by scripts/l10n.sh.
]]

local GetText = require("gettext")
local logger = require("logger")

local L10n = {}

-- The plugin's l10n folder, beside this file's pbui/base
local function pluginDir()
    local source = debug.getinfo(1, "S").source
    return source:match("^@(.*)/pbui/base/[^/]*$") or "."
end

-- A copy of a catalog table, a level down for plural entries ({ [n] = text }), which
-- loadMO fills in place
local function copy(t)
    local c = {}
    for k, v in pairs(t) do
        if type(v) == "table" then
            local vc = {}
            for n, s in pairs(v) do
                vc[n] = s
            end
            c[k] = vc
        else
            c[k] = v
        end
    end
    return c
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

--- Adds pbui's catalog for KOReader's language to KOReader's, keeping KOReader's own
-- entries. dir and lang are for the tests: the plugin's l10n folder and KOReader's
-- language by default. Returns the file loaded, or nil.
function L10n.load(dir, lang)
    dir = dir or pluginDir() .. "/l10n"
    lang = lang or GetText.current_lang
    if not lang or lang == "C" then return end
    local file = L10n.catalog(dir, lang)
    if not file then return end

    local translation, context = copy(GetText.translation), {}
    for ctx, t in pairs(GetText.context) do
        context[ctx] = copy(t)
    end
    local plural = GetText.getPlural
    -- A catalog it can't read (one with no plural rule makes loadMO throw) mustn't stop
    -- pbui loading, or leave KOReader's catalog half changed
    local done, result = pcall(GetText.loadMO, file)
    local ok = done and result
    -- KOReader's catalog has the say on its own entries, and on the language's plural rule
    for k, v in pairs(translation) do
        GetText.translation[k] = v
    end
    for ctx, t in pairs(context) do
        for k, v in pairs(t) do
            GetText.context[ctx][k] = v
        end
    end
    GetText.getPlural = plural
    if not ok then
        logger.warn("pbui: couldn't load", file, not done and result or "")
        return
    end
    logger.dbg("pbui: translations from", file)
    return file
end

return L10n
