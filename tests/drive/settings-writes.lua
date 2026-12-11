-- Every setting pbui saves, written once and read back through KOReader's own files: each of
-- Options' setters (a new one fails here until it's listed) and each of pbui's settings in
-- Tools > PocketBook UI. Saved and opened again as KOReader does, each reads back as it was
-- set. drive.lua and checksettings.lua then check what's left for anything KOReader would
-- lose or fail to read.
return function(d)
    local DocSettings = require("docsettings")
    local LuaSettings = require("luasettings")
    local MenuItems = require("pbui/reader/menuitems")
    local Options = require("pbui/base/options")
    local ui = d.reader()
    d.wait(0.5)

    -- Global settings: { setter, value, getter }
    local global = {
        setStreamline = { false, Options.streamline },
        setPages = { false, Options.pages },
        setPagesLeft = { true, Options.pagesLeft },
        setStatusBar = { true, Options.statusBar },
        setOwnPanel = { true, Options.ownPanel },
        setSilentWifi = { false, Options.silentWifi },
        setWakeSync = { false, Options.wakeSync },
        setAutowarmthMode = { 2, Options.autowarmthMode },
        setDictNoteMode = { "context", Options.dictNoteMode },
        setDictModeNotice = { false, Options.dictModeNotice },
        setDictFontPt = { 12.5, Options.dictFontPt },
        setNoteHelp = { false, Options.noteHelp },
        setNotesSort = { "newest", Options.notesSort },
        setNotesTextSize = { 3, Options.notesTextSize },
    }
    -- The book's, given the reader: { value, getter } (the getter given the reader too)
    local reader = {
        setLineSpacing = { "large", Options.lineSpacing },
        setMargins = { "small", Options.margins },
        setHyphenation = { not Options.hyphenation(ui), Options.hyphenation },
        setFontPoints = { Options.fontPoints(ui) + 1, Options.fontPoints },
        setFont = { Options.font(ui), Options.font },
        setWeight = { "bold", Options.weight },
        setKoreaderFooter = {
            not Options.koreaderFooter(),
            function()
                return Options.koreaderFooter()
            end,
        },
        setPageLabels = { Options.pageLabels(ui), Options.pageLabels },
        setRotation = { Options.rotation(), Options.rotation },
        setAutoRotation = {
            Options.autoRotation(),
            function()
                return Options.autoRotation()
            end,
        },
    }

    local unlisted = {}
    for name, fn in pairs(Options) do
        if
            type(fn) == "function"
            and name:match("^set%u")
            and not (global[name] or reader[name])
        then
            table.insert(unlisted, name)
        end
    end
    table.sort(unlisted)
    d.check(
        #unlisted == 0,
        "every Options setter is listed here (" .. table.concat(unlisted, ", ") .. ")"
    )

    for name, t in pairs(global) do
        Options[name](t[1])
        d.check(t[2]() == t[1], name .. "(" .. tostring(t[1]) .. ") reads back")
    end
    for name, t in pairs(reader) do
        Options[name](ui, t[1])
        d.wait(0.5)
        d.check(t[2](ui) == t[1], name .. "(" .. tostring(t[1]) .. ") reads back")
    end

    -- pbui's settings in Tools > PocketBook UI, the PocketBook-only ones too: each flipped
    -- as its row does; turned back after the files are read
    local flipped = {}
    for _i, setting in ipairs(MenuItems.SETTINGS) do
        local was = setting.get()
        setting.set(not was)
        d.check(setting.get() == not was, setting.id .. " flipped")
        flipped[setting] = was
    end

    -- Saved, and opened again as KOReader opens them: every pbui setting as it was set
    G_reader_settings:flush()
    local saved = LuaSettings:open(G_reader_settings.file)
    local differ = {}
    for k, v in pairs(G_reader_settings.data) do
        if type(k) ~= "string" then
            table.insert(differ, tostring(k))
        elseif k:match("^pbui_") and saved:readSetting(k) ~= v then
            table.insert(differ, k)
        end
    end
    d.check(
        #differ == 0,
        "settings.reader.lua reads back as set (" .. table.concat(differ, ", ") .. ")"
    )

    ui:saveSettings()
    local book = DocSettings:open(ui.document.file)
    local spacing = book:readSetting("pbui_line_spacing")
    local margins = book:readSetting("pbui_margins")
    d.check(spacing and spacing.name == "large", "the book's line spacing reads back")
    d.check(
        margins and margins.name == "small" and #margins.values == 4,
        "the book's margins read back"
    )

    for setting, was in pairs(flipped) do
        setting.set(was)
    end
    Options.setWeight(ui, "regular")
    Options.setKoreaderFooter(ui, false)
    d.wait(0.5)
end
