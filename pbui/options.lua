--[[--
The reader's settings the Settings and Rotate sheets show, read from and written to
KOReader as its own menus do.

The firmware has three line spacings and three margins where KOReader has many; each of
the firmware's is one of KOReader's, and a book set to any other shows none chosen. Font
sizes are in points, as the firmware shows them; KOReader's sizes are scaled pixels.
]]

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Options = {}

-- Line spacing, in KOReader's percent
Options.LINE_SPACINGS = {
    small = G_defaults:readSetting("DCREREADER_CONFIG_LINE_SPACE_PERCENT_SMALL"),
    middle = G_defaults:readSetting("DCREREADER_CONFIG_LINE_SPACE_PERCENT_MEDIUM"),
    large = G_defaults:readSetting("DCREREADER_CONFIG_LINE_SPACE_PERCENT_LARGE"),
}

-- Margins, in KOReader's unscaled sizes: the middle one is KOReader's default
Options.MARGINS = {
    small = { h = 5, t = 5, b = 5 },
    middle = {
        h = G_defaults:readSetting("DCREREADER_CONFIG_H_MARGIN_SIZES_MEDIUM")[1],
        t = G_defaults:readSetting("DCREREADER_CONFIG_T_MARGIN_SIZES_LARGE"),
        b = G_defaults:readSetting("DCREREADER_CONFIG_B_MARGIN_SIZES_LARGE"),
    },
    large = { h = 30, t = 30, b = 30 },
}

-- The firmware's font size range, in points
Options.MIN_POINTS = 6
Options.MAX_POINTS = 40

local function configurable(ui)
    return ui.document and ui.document.configurable or {}
end

local function send(ui, name, ...)
    ui:handleEvent(Event:new(name, ...))
end

-- Line spacing --------------------------------------------------------------------------

function Options.lineSpacing(ui)
    local value = configurable(ui).line_spacing
    for name, percent in pairs(Options.LINE_SPACINGS) do
        if percent == value then return name end
    end
end

function Options.setLineSpacing(ui, name)
    send(ui, "SetLineSpace", Options.LINE_SPACINGS[name])
end

-- Margins -------------------------------------------------------------------------------

function Options.margins(ui)
    local c = configurable(ui)
    local h = c.h_page_margins or {}
    for name, m in pairs(Options.MARGINS) do
        if h[1] == m.h and h[2] == m.h and c.t_page_margin == m.t and c.b_page_margin == m.b then
            return name
        end
    end
end

-- As KOReader's bottom menu does: the settings it saves, then the margins themselves
function Options.setMargins(ui, name)
    local m = Options.MARGINS[name]
    local c = configurable(ui)
    c.h_page_margins = { m.h, m.h }
    c.t_page_margin = m.t
    c.b_page_margin = m.b
    local margins = { m.h, m.t, m.h, m.b }
    if ui.typeset then ui.typeset.unscaled_margins = margins end
    send(ui, "SetPageMargins", margins)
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

function Options.sizeToPoints(size)
    return size * pixelsPerSize() * 72 / Screen:getDPI()
end

function Options.pointsToSize(pt)
    local size = pt * Screen:getDPI() / 72 / pixelsPerSize()
    -- KOReader steps sizes by halves
    return math.floor(size * 2 + 0.5) / 2
end

function Options.fontPoints(ui)
    local size = configurable(ui).font_size or G_defaults:readSetting("DCREREADER_CONFIG_DEFAULT_FONT_SIZE")
    local pt = math.floor(Options.sizeToPoints(size) + 0.5)
    return math.max(Options.MIN_POINTS, math.min(Options.MAX_POINTS, pt))
end

function Options.setFontPoints(ui, pt)
    pt = math.max(Options.MIN_POINTS, math.min(Options.MAX_POINTS, pt))
    send(ui, "SetFontSize", Options.pointsToSize(pt))
end

-- Fonts ---------------------------------------------------------------------------------

--- The fonts KOReader can use, sorted as its menu sorts them: { name, file, index }.
function Options.fonts(ui)
    local cre = require("document/credocument"):engineInit()
    local names = cre.getFontFaces()
    if ui.font and ui.font.sortFaceList then names = ui.font:sortFaceList(names) end
    local fonts = {}
    for _, name in ipairs(names) do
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

-- The reading page (drawn by the plugin, see page.lua) ----------------------------------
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

function Options.setPages(on) G_reader_settings:saveSetting("pbui_pages", on) end
function Options.setPagesLeft(on) G_reader_settings:saveSetting("pbui_pages_left", on) end
function Options.setStatusBar(on) G_reader_settings:saveSetting("pbui_status_bar", on) end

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
function Options.setPageLabels(ui, on)
    if not Options.hasPageMap(ui) then return end
    local pagemap = ui.pagemap
    pagemap.page_labels_cache = nil
    pagemap.use_page_labels = on
    ui.doc_settings:saveSetting("pagemap_use_page_labels", on)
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
