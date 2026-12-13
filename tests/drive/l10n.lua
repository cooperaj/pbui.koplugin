-- pbui's catalog comes first for pbui's strings, KOReader's covers the rest, and
-- KOReader's own catalog is left as it was.
return function(d)
    local GetText = require("gettext")
    local L10n = require("pbui/base/l10n")
    local repo = debug.getinfo(1, "S").source:match("^@(.*)/tests/drive/[^/]*$")
    local dir = repo .. "/tests/fixtures/l10n"
    local lang = GetText.current_lang
    local one = "Successfully downloaded 1 file from Dropbox to local storage."
    local many = "Successfully downloaded %1 files from Dropbox to local storage."

    d.check(L10n.load(dir, "C") == nil, "English: nothing loaded")
    d.check(L10n.catalog(dir, "de_AT") == dir .. "/de/pbui.mo", "de_AT falls back to de")
    d.check(L10n.catalog(dir, "fr") == nil, "no catalog for fr")
    d.check(L10n.load(dir, "fr") == nil, "fr: nothing loaded")

    GetText.changeLang("de")
    d.check(GetText("Settings") == "Einstellungen", "KOReader's German loaded")
    local plural = GetText.getPlural
    local koreader_count = 0
    for _k in pairs(GetText.translation) do
        koreader_count = koreader_count + 1
    end

    d.check(L10n.load(dir) == dir .. "/de/pbui.mo", "pbui's German loaded")
    d.check(L10n("Settings") == "pbui-Einstellungen", "pbui's wins for pbui")
    d.check(L10n("DARKmode") == "Dunkelmodus", "pbui fills a gap")
    d.check(
        L10n("Bookmarks") == GetText("Bookmarks") and L10n("Bookmarks") ~= "Bookmarks",
        "KOReader's for the rest"
    )
    d.check(L10n("No such string") == "No such string", "neither: the English")
    d.check(L10n.pgettext("pbui", "Rotate") == "Drehen", "pbui's own context")
    d.check(L10n.pgettext("pbui", "Note") == "Note", "context, neither: the English")
    d.check(L10n.ngettext(one, many, 3) == "pbui: %1 Dateien", "pbui's plural")
    d.check(L10n.ngettext(one, many, 1) == "pbui: eine Datei", "pbui's singular")

    -- KOReader's own catalog, as it was
    d.check(GetText("Settings") == "Einstellungen", "KOReader's Settings untouched")
    d.check(GetText("DARKmode") == "DARKmode", "KOReader's catalog not added to")
    d.check(GetText.ngettext(one, many, 3):match("^Erfolgreich"), "KOReader's plural untouched")
    d.check(GetText.getPlural == plural, "KOReader's plural rule kept")
    local count = 0
    for _k in pairs(GetText.translation) do
        count = count + 1
    end
    d.check(count == koreader_count, "KOReader's catalog the same size")

    -- One loadMO can't read (no plural rule) is passed over: pbui's catalog is then empty
    d.check(L10n.load(dir, "xx") == nil, "unreadable catalog: nothing loaded")
    d.check(L10n("Settings") == "Einstellungen", "unreadable catalog: KOReader's")
    d.check(GetText("Settings") == "Einstellungen", "unreadable catalog: KOReader's untouched")

    -- KOReader's plugin list: _meta.lua's text from pbui's catalog, after main.lua has
    -- loaded it, or loaded by _meta.lua itself when the plugin's disabled
    local german = "Lässt den Reader wie den eigenen Reader von PocketBook aussehen"
    L10n.load()
    local meta = dofile(repo .. "/_meta.lua")
    d.check(meta.description:find(german, 1, true), "the plugin list's description in German")
    L10n.translation, L10n.loaded = {}, false
    meta = dofile(repo .. "/_meta.lua")
    d.check(meta.description:find(german, 1, true), "and when the plugin's disabled")

    GetText.changeLang(lang)
    L10n.load()
end
