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

-- The status bar's items (KOReader's footer) --------------------------------------------

-- An item of KOReader's status bar menu, found by its title, so turning it on and off
-- goes through all that the menu does
local function footerMenuItem(footer, option)
    local items = {}
    footer:addToMainMenu(items)
    local title = footer:textOptionTitles(option)
    local function find(list)
        for _, item in pairs(list) do
            if type(item) == "table" then
                if item.text_func and item.callback and item.text_func() == title then return item end
                if item.sub_item_table then
                    local found = find(item.sub_item_table)
                    if found then return found end
                end
            end
        end
    end
    return find(items)
end

-- KOReader's status bar shows either all its enabled items at once, or one of them at a
-- time (a tap on it moves to the next). The Display switches respect whichever it's set to:
-- all at once, they add and remove their item; one at a time, they choose the one shown,
-- so only one of them can be on, and switching off the shown one hides the bar rather
-- than moving on to another item. The rest of KOReader's settings for it are left alone.

local function footerMode(footer, mode)
    footer.mode = mode
    footer:applyFooterMode()
    G_reader_settings:saveSetting("reader_footer_mode", mode)
    footer:refreshFooter(true, true)
    footer:rescheduleFooterAutoRefreshIfNeeded()
end

--- Whether the status bar shows the item ("page_progress", "pages_left"...).
function Options.footerItem(ui, option)
    local footer = ui.view and ui.view.footer
    if not footer or not ui.view.footer_visible then return false end
    if footer.settings.all_at_once then
        return footer.settings[option] == true
    end
    return footer.mode == footer.mode_list[option] and footer.settings[option] == true
end

function Options.setFooterItem(ui, option, on)
    local footer = ui.view and ui.view.footer
    if not footer then return end
    local mode = footer.mode_list[option]
    if on then
        -- Enabled in KOReader's settings, through its own menu
        if not footer.settings[option] then
            local item = footerMenuItem(footer, option)
            if item then item.callback() end
        end
        if footer.settings.all_at_once then
            -- Shown, if the bar was hidden, as KOReader's "Show progress bar" does
            if not ui.view.footer_visible then footerMode(footer, footer.mode_list.page_progress) end
        elseif footer.mode ~= mode or not ui.view.footer_visible then
            footerMode(footer, mode)
        end
    elseif footer.settings.all_at_once then
        if footer.settings[option] then
            local item = footerMenuItem(footer, option)
            if item then item.callback() end
        end
    elseif footer.mode == mode then
        -- Stays in KOReader's list of items a tap moves through
        footerMode(footer, footer.mode_list.off)
    end
end

-- The firmware's status bar over the page (drawn by the plugin) -------------------------

function Options.statusBar()
    return G_reader_settings:isTrue("pbui_status_bar")
end

function Options.setStatusBar(on)
    G_reader_settings:saveSetting("pbui_status_bar", on)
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
