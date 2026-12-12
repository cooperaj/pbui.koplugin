-- pbui's catalog is added to KOReader's: it fills the gaps and leaves KOReader's own
-- translations as they are.
return function(d)
    local GetText = require("gettext")
    local L10n = require("pbui/base/l10n")
    local _ = GetText
    local C_ = GetText.pgettext
    local N_ = GetText.ngettext
    local repo = debug.getinfo(1, "S").source:match("^@(.*)/tests/drive/[^/]*$")
    local dir = repo .. "/tests/fixtures/l10n"
    local lang = GetText.current_lang

    d.check(L10n.load(dir, "C") == nil, "English: nothing loaded")
    d.check(L10n.catalog(dir, "de_AT") == dir .. "/de/pbui.mo", "de_AT falls back to de")
    d.check(L10n.catalog(dir, "fr") == nil, "no catalog for fr")
    d.check(L10n.load(dir, "fr") == nil, "fr: nothing loaded")

    GetText.changeLang("de")
    d.check(_("Settings") == "Einstellungen", "KOReader's German loaded")
    d.check(_("DARKmode") == "DARKmode", "DARKmode untranslated before")
    local plural = GetText.getPlural

    d.check(L10n.load(dir) == dir .. "/de/pbui.mo", "pbui's German loaded")
    d.check(_("DARKmode") == "Dunkelmodus", "pbui fills a gap")
    d.check(C_("pbui", "Rotate") == "Drehen", "pbui's own context")
    d.check(_("Settings") == "Einstellungen", "KOReader's translation kept")
    local one = "Successfully downloaded 1 file from Dropbox to local storage."
    local many = "Successfully downloaded %1 files from Dropbox to local storage."
    d.check(N_(one, many, 3):match("^Erfolgreich"), "KOReader's plural kept")
    d.check(N_(one, many, 1):match("^Erfolgreich 1"), "KOReader's singular kept")
    d.check(GetText.getPlural == plural, "KOReader's plural rule kept")

    -- One loadMO can't read (no plural rule) is passed over, KOReader's catalog untouched
    d.check(L10n.load(dir, "xx") == nil, "unreadable catalog: nothing loaded")
    d.check(_("Settings") == "Einstellungen", "unreadable catalog: KOReader's kept")
    d.check(_("DARKmode") == "Dunkelmodus", "unreadable catalog: pbui's earlier kept")

    GetText.changeLang(lang)
end
