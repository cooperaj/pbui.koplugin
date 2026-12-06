--[[--
The reader's settings the Settings and Rotate sheets show, read from and written to
KOReader as its own menus do.

The firmware has three line spacings and three margins where KOReader has many. The Page
tab's buttons set the firmware's, converted to KOReader's units; a book set any other way
(KOReader's own menus) shows none chosen. Font
sizes are in points, as the firmware shows them; KOReader's sizes are scaled pixels.
]]

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local CreDocument = require("document/credocument")
local Theme = require("pbui/base/theme")
local freetype = require("ffi/freetype")

local Options = {}

-- The firmware's line spacings, in percent of the font size (its
-- /mnt/ext1/system/reader/linespacing.cfg), as its Page tab's three buttons
Options.LINE_SPACINGS = { small = 112, middle = 132, large = 180 }

-- The firmware's margins (its /mnt/ext1/system/reader/margins.cfg): per side, in percent
-- of the page's width, as CSS paddings are, by whether its page counter ("pager") and
-- status bar ("panel") show. The Page tab's buttons are none, normal and large.
Options.MARGINS = {
    small = {
        [""] = { 2, 2, 2, 1 },
        pager = { 2, 2, 1.2, 0 },
        panel = { 2, 2, 0.7, 0 },
        ["pager-panel"] = { 2, 2, 0.5, 0 },
    },
    middle = {
        [""] = { 4, 4, 2.2, 2.5 },
        pager = { 4, 4, 3, 0 },
        panel = { 4, 4, 2.5, 0 },
        ["pager-panel"] = { 4, 4, 2.4, 0 },
    },
    large = {
        [""] = { 6, 6, 5, 4 },
        pager = { 6, 6, 5, 1 },
        panel = { 6, 6, 4, 1 },
        ["pager-panel"] = { 6, 6, 4, 1 },
    },
}
-- Each side is also this much further in: the firmware's text starts dp(21.1), dp(32.6) and
-- dp(45.1) in for 2, 4 and 6% of a dp(581) wide capture (`stock-page-margins-none`,
-- `stock-page-middle`, `stock-page-margins-large`), dp(9.66) more than the percentages, and the
-- tops move as the percentages of the width do
Options.MARGIN_BASE = 9.66 -- dp

-- The firmware's font size range, in points
Options.MIN_POINTS = 6
Options.MAX_POINTS = 40

local function configurable(ui)
    return ui.document and ui.document.configurable or {}
end

local function send(ui, name, ...)
    ui:handleEvent(Event:new(name, ...))
end

-- The presets in effect ------------------------------------------------------------------
-- A book's chosen preset is kept with the values it set. It's in effect while the book's
-- values are still those: set any other way (KOReader's own menus), none is, and the Page
-- tab shows none chosen. Recomputed (Options.refreshPresets) when what it depends on
-- changes: the page counter and status bar, the screen's width, the font.

local function stored(ui, key)
    return ui.doc_settings and ui.doc_settings:readSetting(key)
end

local function store(ui, key, value)
    if ui.doc_settings then ui.doc_settings:saveSetting(key, value) end
end

-- Line spacing --------------------------------------------------------------------------

-- The current font's line height ("normal", what KOReader's percent scales) per pixel of
-- its size, from FreeType as crengine takes it (lvfntman.cpp: size->metrics.height)
local heights = {}
local function lineHeightPerSize(ui)
    local name = Options.font(ui)
    if not name then return nil end
    if heights[name] == nil then
        heights[name] = false
        local ok, ratio = pcall(function()
            local cre = CreDocument:engineInit()
            local file, index = cre.getFontFaceFilenameAndFaceIndex(name)
            if not file then
                file, index = cre.getFontFaceFilenameAndFaceIndex(name, nil, true)
            end
            local size = freetype.newFaceSize(file, 1000, index)
            local h = size:getHeightAndAscender()
            size:done()
            return h / 1000
        end)
        if ok and ratio and ratio > 0 then heights[name] = ratio end
    end
    return heights[name] or nil
end

--- KOReader's percent for a firmware line spacing with the current font: the firmware's
--- is of the font size, KOReader's of the font's line height. Lines whose height the book
--- sets are scaled by it too, as KOReader always does.
function Options.lineSpacingPercent(ui, name)
    local ratio = lineHeightPerSize(ui) or 1.2
    return math.floor(Options.LINE_SPACINGS[name] / ratio + 0.5)
end

--- Whether a book's settings (the document settings, as onReadSettings has them) hold the
--- preset yet
function Options.hasLineSpacing(doc_settings)
    return doc_settings:has("pbui_line_spacing")
end

function Options.lineSpacing(ui)
    local s = stored(ui, "pbui_line_spacing")
    if s and s.percent == configurable(ui).line_spacing then return s.name end
    return nil
end

function Options.setLineSpacing(ui, name)
    local percent = Options.lineSpacingPercent(ui, name)
    store(ui, "pbui_line_spacing", { name = name, percent = percent })
    send(ui, "SetLineSpace", percent)
end

-- Margins -------------------------------------------------------------------------------

--- KOReader's unscaled margins { left, top, right, bottom } for a firmware margin preset,
--- as the page shows now. The plugin's own lines' room is added on top (pageoverlay.lua).
local function presetMargins(name)
    local variant = (Options.pages() or Options.pagesLeft()) and "pager" or ""
    if Options.statusBar() then variant = variant == "" and "panel" or "pager-panel" end
    local pct = Options.MARGINS[name][variant]
    local w = Screen:getWidth()
    local base = Screen:scaleBySize(10000) / 10000
    local function unscaled(p)
        return math.floor((p / 100 * w + Theme.dp(Options.MARGIN_BASE)) / base + 0.5)
    end
    return { unscaled(pct[1]), unscaled(pct[3]), unscaled(pct[2]), unscaled(pct[4]) }
end

local function currentMargins(ui)
    local c = configurable(ui)
    local h = c.h_page_margins or {}
    return { h[1], c.t_page_margin, h[2], c.b_page_margin }
end

local function same(a, b)
    for i = 1, 4 do
        if a[i] ~= b[i] then return false end
    end
    return true
end

function Options.hasMargins(doc_settings)
    return doc_settings:has("pbui_margins")
end

function Options.margins(ui)
    local s = stored(ui, "pbui_margins")
    if s and s.values and same(s.values, currentMargins(ui)) then return s.name end
    return nil
end

-- As KOReader's bottom menu does: the settings it saves, then the margins themselves
function Options.setMargins(ui, name)
    local margins = presetMargins(name)
    store(ui, "pbui_margins", { name = name, values = margins })
    local config = configurable(ui)
    config.h_page_margins = { margins[1], margins[3] }
    config.t_page_margin = margins[2]
    config.b_page_margin = margins[4]
    if ui.typeset then ui.typeset.unscaled_margins = margins end
    send(ui, "SetPageMargins", margins)
end

--- The presets in effect set again for what they depend on now. Returns whether the
--- margins were (they lay the book out again themselves).
function Options.refreshPresets(ui)
    local spacing = Options.lineSpacing(ui)
    if spacing and Options.lineSpacingPercent(ui, spacing) ~= configurable(ui).line_spacing then
        Options.setLineSpacing(ui, spacing)
    end
    local margins = Options.margins(ui)
    if margins and not same(presetMargins(margins), currentMargins(ui)) then
        Options.setMargins(ui, margins)
        return true
    end
    return false
end

-- Hyphenation ---------------------------------------------------------------------------

function Options.hyphenation(ui)
    return ui.typography and ui.typography.hyphenation or false
end

-- As KOReader's Hyphenation menu does
function Options.setHyphenation(ui, on)
    if not ui.typography then return end
    ui.typography.hyphenation = on
    ui.document:setTextHyphenation(on)
    send(ui, "UpdatePos")
end

-- Font size -----------------------------------------------------------------------------

-- KOReader's sizes are scaled for the screen (Screen:scaleBySize) and then are pixels
local function pixelsPerSize()
    return Screen:scaleBySize(10000) / 10000
end

local function sizeToPoints(size)
    return size * pixelsPerSize() * 72 / Screen:getDPI()
end

local function pointsToSize(pt)
    local size = pt * Screen:getDPI() / 72 / pixelsPerSize()
    -- KOReader steps sizes by halves
    return math.floor(size * 2 + 0.5) / 2
end

function Options.fontPoints(ui)
    local size = configurable(ui).font_size
        or G_defaults:readSetting("DCREREADER_CONFIG_DEFAULT_FONT_SIZE")
    local pt = math.floor(sizeToPoints(size) + 0.5)
    return math.max(Options.MIN_POINTS, math.min(Options.MAX_POINTS, pt))
end

function Options.setFontPoints(ui, pt)
    pt = math.max(Options.MIN_POINTS, math.min(Options.MAX_POINTS, pt))
    send(ui, "SetFontSize", pointsToSize(pt))
end

-- Fonts ---------------------------------------------------------------------------------

--- The fonts KOReader can use, sorted as its menu sorts them: { name, file, index }.
function Options.fonts(ui)
    local cre = CreDocument:engineInit()
    local names = cre.getFontFaces()
    if ui.font and ui.font.sortFaceList then names = ui.font:sortFaceList(names) end
    local fonts = {}
    for _index, name in ipairs(names) do
        local file, index = cre.getFontFaceFilenameAndFaceIndex(name)
        if not file then
            -- Fonts that only come in italic, as script fonts can
            file, index = cre.getFontFaceFilenameAndFaceIndex(name, nil, true)
        end
        table.insert(fonts, { name = name, file = file, index = index })
    end
    return fonts
end

function Options.font(ui)
    return ui.font and ui.font.font_face
end

function Options.setFont(ui, name)
    send(ui, "SetFont", name)
end

-- KOReader has no italic for a whole book. Bold is its font weight.
function Options.weight(ui)
    local weight = configurable(ui).font_base_weight or 0
    if weight == 0 then return "regular" end
    if weight >= 1 then return "bold" end
end

function Options.setWeight(ui, name)
    send(ui, "SetFontBaseWeight", name == "bold" and 1 or 0)
end

-- The reading page (drawn by the plugin, see pageoverlay.lua) ----------------------------------
-- Global, as the firmware's are

--- The page counter at the bottom, "7 / 194". On by default, as the firmware's.
function Options.pages()
    return G_reader_settings:nilOrTrue("pbui_pages")
end

--- "174 pages to next chapter", under the counter.
function Options.pagesLeft()
    return G_reader_settings:isTrue("pbui_pages_left")
end

--- The system's status bar along the top.
function Options.statusBar()
    return G_reader_settings:isTrue("pbui_status_bar")
end

--- Streamline interactions (on unless turned off): the firmware's questions and notices
--- that follow something chosen on purpose are left out (pbmessage.lua's skippable)
function Options.streamline()
    return G_reader_settings:nilOrTrue("pbui_streamline")
end
function Options.setStreamline(on)
    G_reader_settings:saveSetting("pbui_streamline", on)
end

function Options.setPages(on)
    G_reader_settings:saveSetting("pbui_pages", on)
end
function Options.setPagesLeft(on)
    G_reader_settings:saveSetting("pbui_pages_left", on)
end
function Options.setStatusBar(on)
    G_reader_settings:saveSetting("pbui_status_bar", on)
end

-- Other settings of the plugin ------------------------------------------------------------
-- Global, each with its default. (Keep the page on screen as KOReader starts is in
-- firstpaint.lua: its userpatch runs before the plugin's folder is on package.path.)

--- Wi-Fi switched on and off by the plugin without KOReader's messages. On by default.
function Options.silentWifi()
    return G_reader_settings:nilOrTrue("pbui_silent_wifi")
end
function Options.setSilentWifi(on)
    G_reader_settings:saveSetting("pbui_silent_wifi", on)
end

--- Sync on waking from sleep. On by default.
function Options.wakeSync()
    return G_reader_settings:nilOrTrue("pbui_wake_sync")
end
function Options.setWakeSync(on)
    G_reader_settings:saveSetting("pbui_wake_sync", on)
end

--- KOReader's auto warmth mode (1 is its "sun", 0 off) it was last turned off from, as it
--- doesn't keep one of its own. Sun by default.
function Options.autowarmthMode()
    return G_reader_settings:readSetting("pbui_autowarmth_mode") or 1
end
function Options.setAutowarmthMode(mode)
    G_reader_settings:saveSetting("pbui_autowarmth_mode", mode)
end

--- What a dictionary note saves: "word", "definition", "context" or "all" (the default)
function Options.dictNoteMode()
    return G_reader_settings:readSetting("pbui_dict_note") or "all"
end
function Options.setDictNoteMode(mode)
    G_reader_settings:saveSetting("pbui_dict_note", mode)
end

--- The dictionary mode's notice on entering it. On by default.
function Options.dictModeNotice()
    return G_reader_settings:nilOrTrue("pbui_dict_mode_notice")
end
function Options.setDictModeNotice(on)
    G_reader_settings:saveSetting("pbui_dict_mode_notice", on)
end

--- The dictionary panel's definition size, in points
Options.DICT_FONT_PT = 10.65
function Options.dictFontPt()
    return G_reader_settings:readSetting("pbui_dict_font_pt") or Options.DICT_FONT_PT
end
function Options.setDictFontPt(pt)
    G_reader_settings:saveSetting("pbui_dict_font_pt", pt)
end

--- The note mode's help on entering it. On by default.
function Options.noteHelp()
    return G_reader_settings:nilOrTrue("pbui_note_help")
end
function Options.setNoteHelp(on)
    G_reader_settings:saveSetting("pbui_note_help", on)
end

--- The notes list's sort (Notes.SORTS' ids), by page, first to last by default
function Options.notesSort()
    return G_reader_settings:readSetting("pbui_notes_sort") or "page_asc"
end
function Options.setNotesSort(sort)
    G_reader_settings:saveSetting("pbui_notes_sort", sort)
end

--- The notes list's text size step, 1 (the default) to 5 (not clamped here)
function Options.notesTextSize()
    return G_reader_settings:readSetting("pbui_notes_text_size") or 1
end
function Options.setNotesTextSize(step)
    G_reader_settings:saveSetting("pbui_notes_text_size", step)
end

-- KOReader's own status bar (its footer) ------------------------------------------------
-- Hidden unless asked for: the reading page has the firmware's lines instead. Hiding it
-- doesn't touch KOReader's settings for it, so turned back on it's as it was configured.

function Options.koreaderFooter()
    return G_reader_settings:isTrue("pbui_koreader_footer")
end

--- Shows or hides KOReader's footer to match the setting. With refresh, lays the book
--- out again for the space it takes (not needed before the book is first laid out).
function Options.applyKoreaderFooter(ui, refresh)
    local footer = ui.view and ui.view.footer
    if not footer then return end
    local want = Options.koreaderFooter()
    if want == (ui.view.footer_visible == true) then return end
    if want then
        local mode = G_reader_settings:readSetting("reader_footer_mode")
        if not mode or mode == footer.mode_list.off then mode = footer.mode_list.page_progress end
        footer.mode = mode
    else
        footer.mode = footer.mode_list.off
    end
    footer:applyFooterMode()
    if refresh then
        footer:refreshFooter(true, true)
        footer:rescheduleFooterAutoRefreshIfNeeded()
    end
end

function Options.setKoreaderFooter(ui, on)
    G_reader_settings:saveSetting("pbui_koreader_footer", on)
    Options.applyKoreaderFooter(ui, true)
end

-- The book's own page numbers -----------------------------------------------------------

function Options.hasPageMap(ui)
    return ui.pagemap ~= nil and ui.document.hasPageMap ~= nil and ui.document:hasPageMap() or false
end

function Options.pageLabels(ui)
    return Options.hasPageMap(ui) and ui.pagemap.use_page_labels == true
end

-- As KOReader's page map menu does
function Options.setPageLabels(ui, enabled)
    if not Options.hasPageMap(ui) then return end
    local pagemap = ui.pagemap
    pagemap.page_labels_cache = nil
    pagemap.use_page_labels = enabled
    ui.doc_settings:saveSetting("pagemap_use_page_labels", enabled)
    UIManager:broadcastEvent(Event:new("UsePageLabelsUpdated"))
end

-- Rotation ------------------------------------------------------------------------------

--- 0 upright, 1 turned clockwise, 2 upside down, 3 turned anticlockwise.
function Options.rotation()
    return Screen:getRotationMode()
end

function Options.setRotation(ui, mode)
    send(ui, "SetRotationMode", mode)
end

function Options.hasAutoRotation()
    return Device:hasGSensor()
end

function Options.autoRotation()
    return Device:hasGSensor() and not G_reader_settings:isTrue("input_ignore_gsensor")
end

function Options.setAutoRotation(ui, on)
    if Options.autoRotation() ~= on then send(ui, "ToggleGSensor") end
end

return Options
