--[[--
PocketBook UI: makes KOReader's reading view look and work like PocketBook's own reader.

@module koplugin.pbui
--]]

local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

-- The plugin's folder is only on package.path while this file loads, so every module of
-- its own is required here, up front. Its translations come first: some modules translate
-- as they load
local _ = require("pbui/base/l10n")
_.load()
local A2 = require("pbui/device/a2")
local BookmarkFlag = require("pbui/reader/bookmarkflag")
local BootLogo = require("pbui/device/bootlogo")
local Contents = require("pbui/contents/contents")
local DictMode = require("pbui/dict/dictmode")
local Dictionary = require("pbui/dict/dictionary")
local DisplayTab = require("pbui/sheet/displaytab")
local DocSettings = require("docsettings")
local Event = require("ui/event")
local FastBlit = require("pbui/device/fastblit")
local FirstPaint = require("pbui/device/firstpaint")
local FontTab = require("pbui/sheet/fonttab")
local HighlightColor = require("pbui/device/highlightcolor")
local JitGuard = require("pbui/device/jitguard")
local JumpBack = require("pbui/reader/jumpback")
local Keyboard = require("pbui/widgets/keyboard")
local LightGestures = require("pbui/reader/lightgestures")
local LightSlide = require("pbui/reader/lightslide")
local Menu = require("pbui/reader/menu")
local MenuItems = require("pbui/reader/menuitems")
local NetAgent = require("pbui/device/netagent")
local NoteIcons = require("pbui/notes/noteicons")
local NoteMode = require("pbui/notes/notemode")
local Options = require("pbui/base/options")
local PageLines = require("pbui/reader/pagelines")
local PageSelector = require("pbui/reader/pageselector")
local PageTab = require("pbui/sheet/pagetab")
local PageTurnKeys = require("pbui/reader/pageturnkeys")
local Panel = require("pbui/reader/panel")
local Patch = require("pbui/base/patch")
local RotateTab = require("pbui/sheet/rotatetab")
local Search = require("pbui/reader/search")
local Selection = require("pbui/notes/selection")
local SettingsScreen = require("pbui/reader/settingsscreen")
local Sheet = require("pbui/sheet/sheet")
local SnapNote = require("pbui/snap/snapnote")
local SystemFonts = require("pbui/device/systemfonts")
local SystemNight = require("pbui/device/systemnight")
local SystemPanel = require("pbui/device/systempanel")
local TapZones = require("pbui/base/tapzones")
local Theme = require("pbui/base/theme")
local WakeSync = require("pbui/device/wakesync")
local Wifi = require("pbui/device/wifi")

local PBUI = WidgetContainer:extend {
    name = "pbui",
    is_doc_only = true, -- only the reader, not the file manager
}

-- The middle of the page opens the menu, as in the firmware's reader. Taps further out
-- still turn pages.
local MENU_ZONE = { ratio_x = 1 / 4, ratio_y = 1 / 8, ratio_w = 1 / 2, ratio_h = 3 / 4 }

local function notAvailable()
    UIManager:show(InfoMessage:new { text = _("Not available yet."), timeout = 2 })
end

function PBUI:init()
    logger.info("pbui: loaded, dp scale", Theme.dp_scale)
    -- This reader's state, reached as ui.pbui.state once KOReader has registered the plugin
    -- on the ui (just after init returns; until then it is self.state)
    self.state = {}
    self.open_panel = function(close)
        self:showPanel(close)
    end
    self.page_lines = PageLines:new {
        ui = self.ui,
        open_panel = self.open_panel,
    }
    if self.ui.view then
        self.ui.view:registerViewModule("pbui_page", self.page_lines)
        BookmarkFlag.install(self.ui.view.dogear, self.page_lines)
    end
    self.light_slide = LightSlide.new(self.ui)
    self.state.open_contents = function(tab)
        self:showContents(tab)
    end
    -- Set here so snappreview.lua needn't require note mode, which requires it (through the
    -- margin icons and the note kinds)
    self.state.edit_snapshot = function(item)
        NoteMode.enter(self.ui, { quiet = true }):editSnapshot(item)
    end
    if self.ui.bookmark then
        -- Screenshot notes aren't the page's bookmark (snapnote.lua)
        SnapNote.install(self.ui)
    end
    -- Before the book is first laid out, which happens once every module has read its
    -- settings
    self.page_lines:hookMargins()
    -- Coloured highlights as the firmware shows them: day-mode colour in night mode, and the
    -- HQ colour refresh. Before FastBlit, whose stand-in it then gets
    HighlightColor.install()
    Selection.install(self.ui)
    Dictionary.install(self.ui)
    Search.install(self.ui)
    JumpBack.install(self.ui, self.page_lines)
    Keyboard.install()
    FastBlit.install()
    -- KOReader's per-pixel drawing kept compiled: undoes LuaJIT blacklisting its helpers
    JitGuard.install()
    Wifi.install()
    self:checkWifiSwitch()
    FirstPaint.sync(self.path)
    -- This branch's settings, beside pbui's own (Tools > PocketBook UI), on a PocketBook
    MenuItems.add(Wifi.setting())
    MenuItems.add(WakeSync.setting())
    MenuItems.add(SystemPanel.setting())
    MenuItems.add(FirstPaint.setting(self.path, BootLogo))
    SystemNight.install(self.ui)
    Options.applyKoreaderFooter(self.ui, false)
    self:guardKoreaderFooter()
    self:followFont()
    if self.ui.menu then self.ui.menu:registerToMainMenu(self) end
end

-- The plugin's own settings, in KOReader's Tools tab (menuitems.lua)
function PBUI:addToMainMenu(menu_items)
    MenuItems.addTo(menu_items)
end

-- The line spacing presets are in the font's own units (options.lua): a new font, from
-- the Font tab or KOReader's menu, sets one in effect again. KOReader's font module takes
-- the event, so it doesn't reach the plugin's handlers.
function PBUI:followFont()
    local font = self.ui.font
    if not font then return end
    Patch.wrap(font, "onSetFont", function(original, f, ...)
        local r = original(f, ...)
        Options.refreshPresets(self.ui)
        return r
    end)
end

-- KOReader's status bar comes back with a tap on the bottom of the page (unless its taps
-- are locked) or shows its skim bar with a hold there. While it's hidden by the plugin,
-- those go on to whatever else they would do, turning the page.
function PBUI:guardKoreaderFooter()
    local footer = self.ui.view and self.ui.view.footer
    if not footer then return end
    Patch.wrap(footer, "TapFooter", function(original, f, ...)
        if not Options.koreaderFooter() then return end
        return original(f, ...)
    end)
    Patch.wrap(footer, "onHoldFooter", function(original, f, ...)
        if not Options.koreaderFooter() then return end
        return original(f, ...)
    end)
end

-- KOReader's menu registers its tap zone when the book is ready and again when the screen
-- changes size; this runs after it each time. Taking over its id, rather than adding a
-- zone, keeps links and highlights (which override it) working in the middle of the page.
function PBUI:registerZones()
    if not self.ui.registerTouchZones then return end
    self.ui:registerTouchZones {
        {
            id = "readermenu_tap",
            ges = "tap",
            screen_zone = MENU_ZONE,
            overrides = TapZones.PAGE_TURNS,
            handler = function()
                return self:showMenu()
            end,
        },
        -- The page counter: go to page. Beside it, the tap goes on as before
        {
            id = "pbui_counter_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0.8, ratio_w = 1, ratio_h = 0.2 },
            overrides = TapZones.ids(TapZones.READER_TAPS, TapZones.CONFIG_MENUS),
            handler = function(ges)
                if not self.page_lines:onCounter(ges.pos) then return false end
                self:showPageSelector()
                return true
            end,
        },
        {
            id = "pbui_jumpback_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0.8, ratio_w = 0.6, ratio_h = 0.2 },
            overrides = TapZones.ids(TapZones.READER_TAPS, "pbui_note_icons_tap"),
            handler = function(ges)
                return JumpBack.onTap(self.ui, ges)
            end,
        },
        -- The notes' icons at the page's left edge (noteicons.lua): only a tap or long
        -- press on an icon; anywhere else goes on as before
        {
            id = "pbui_note_icons_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 0.2, ratio_h = 1 },
            overrides = TapZones.READER_TAPS,
            handler = function(ges)
                return NoteIcons.onTap(self.ui, ges)
            end,
        },
        {
            id = "pbui_note_icons_hold",
            ges = "hold",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 0.2, ratio_h = 1 },
            overrides = { "readerhighlight_hold" },
            handler = function(ges)
                return NoteIcons.onHold(self.ui, ges)
            end,
        },
        -- Dictionary mode takes every tap and long press, before anything else does
        {
            id = "pbui_dictmode_tap",
            ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
            overrides = TapZones.ids(
                TapZones.PAGE_CONTENT,
                TapZones.PAGE_TURNS,
                TapZones.CONFIG_MENUS,
                "readerhighlight_tap_select_mode",
                "pbui_counter_tap",
                "pbui_jumpback_tap",
                "pbui_note_icons_tap"
            ),
            handler = function(ges)
                return DictMode.onTap(self.ui, ges)
            end,
        },
        {
            id = "pbui_dictmode_hold",
            ges = "hold",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
            overrides = { "readerhighlight_hold", "pbui_note_icons_hold" },
            handler = function()
                return DictMode.state(self.ui) ~= nil
            end,
        },
    }
    self:registerLightSlide()
end

-- The light's slides at the page's edges (lightslide.lua), before anything else a drag there
-- does. The whole page, as a drag's position is where the finger is now, not where it began
function PBUI:registerLightSlide()
    local zones = {}
    for _i, ges in ipairs { "pan", "pan_release", "swipe", "multiswipe" } do
        table.insert(zones, {
            id = "pbui_light_" .. ges,
            ges = ges,
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
            overrides = TapZones.DRAGS,
            handler = function(ev)
                return self.light_slide:onGesture(ev)
            end,
        })
    end
    self.ui:registerTouchZones(zones)
end

-- Dictionary mode: a page turn closes its panel, unless it's pinned. Quick turns in a row
-- keep the way back to where they started
function PBUI:onPageUpdate(page)
    DictMode.onPageUpdate(self.ui)
    if page then JumpBack.onPageUpdate(self.ui, page) end
end

-- A new book starts on the firmware's middle margins and line spacing, as the firmware's
-- books do: after KOReader's modules have read its settings, before it's laid out. Not a
-- book opened before (it has a sidecar): it keeps its own, with no preset chosen until one
-- is tapped. Changing a laid-out book's margins as it opened left the device's KOReader
-- (v2026.07.2) reloading the old layout after the next margin change's background
-- rendering, the page drawn cut off against the new margins until they changed again.
function PBUI:onReadSettings(config)
    local doc = self.ui.document
    local opened_before = doc and doc.file and DocSettings:hasSidecarFile(doc.file)
    self:startPresets(config, opened_before)
end

function PBUI:startPresets(config, opened_before)
    if opened_before or not (self.ui.rolling and self.ui.typeset and self.ui.font) then return end
    if not Options.hasMargins(config) then Options.setMargins(self.ui, "middle") end
    if not Options.hasLineSpacing(config) then Options.setLineSpacing(self.ui, "middle") end
end

-- KOReader's own way to its menu, a tap at the top of the page (or a swipe down from it, if
-- KOReader's set to swipes), opens the plugin's KOReader settings instead (settings.lua):
-- the status bar's handle opens the firmware's panel, whose settings are the firmware's.
-- As ReaderMenu's handlers, without the bottom settings bar they also show.
function PBUI:takeMenuGestures()
    local menu = self.ui.menu
    if not menu then return end
    local ui = self.ui
    local function open()
        SettingsScreen:new({ ui = ui, open_panel = self.open_panel }):show()
    end
    Patch.replace(menu, "onTapShowMenu", function(m)
        if m.activation_menu == "swipe" then return end
        open()
        return true
    end)
    Patch.replace(menu, "onSwipeShowMenu", function(m, ges)
        if m.activation_menu == "tap" or ges.direction ~= "south" then return end
        open()
        ui:handleEvent(Event:new("HandledAsSwipe")) -- cancel any pan scroll made
        return true
    end)
end

function PBUI:onReaderReady()
    self:takeMenuGestures()
    NoteIcons.install(self.ui)
    self:registerZones()
    -- Once every plugin is in, the Gestures plugin among them
    LightGestures.install(self.ui)
    PageTurnKeys.install(self.ui)
    self.page_lines:applyStatusBarSetting()
    -- A book opening, as a wake: its progress pulled, what was queued sent (wakesync.lua)
    WakeSync.onBookOpen(self.ui)
    -- The firmware's fonts need KOReader's system fonts setting: offered once a start
    SystemFonts.offer()
end

function PBUI:onCloseDocument()
    WakeSync.onCloseDocument()
    PageTurnKeys.restore()
    NoteMode.exit(self.ui)
    self.light_slide:close()
    A2.finish()
    self.page_lines:free()
end

-- Never asleep in A2 (see a2.lua), nor with a wake sync's Wi-Fi on
function PBUI:onSuspend()
    self.light_slide:close()
    A2.finish()
    BootLogo.onSuspend(self.ui)
    WakeSync.onSuspend()
end

-- Awake again: the system's dark mode, if it changed meanwhile, and a sync (wakesync.lua),
-- unless it was only the system panel closing
function PBUI:onResume()
    local from_panel = SystemPanel.isOpen()
    SystemPanel.closed()
    WakeSync.onResume(self.ui, from_panel)
    self:checkWifiSwitch()
    SystemNight.stop()
    SystemNight.follow(self.ui)
end

-- The system panel's Wi-Fi switch, for the status bar's icon: asked as the reader opens
-- and on each Resume (the panel and stock apps, where it changes, come back through it)
function PBUI:checkWifiSwitch()
    if not NetAgent.available() then return end
    NetAgent.checkSwitch(function()
        self.page_lines:repaintStatusBar()
    end)
end

-- The status bar's Wi-Fi icon follows these events. Logged (debug) as some don't come from KOReader
function PBUI:onNetworkConnected()
    logger.dbg("pbui: network connected")
    self.page_lines:repaintStatusBar()
end
function PBUI:onNetworkDisconnected()
    logger.dbg("pbui: network disconnected")
    self.page_lines:repaintStatusBar()
end

function PBUI:onSetDimensions()
    Theme.reset()
    self.light_slide:close()
    if self.menu then
        self.menu:onClose()
        self.menu = nil
    end
    -- Without its on_close: the menu it came from doesn't come back
    if self.page_selector then
        self.page_selector:close()
        self.page_selector = nil
    end
    self:registerZones()
    self.page_lines:applyStatusBarSetting()
    -- The margin presets are in parts of the screen's width
    Options.refreshPresets(self.ui)
    -- The Rotate sheet stays open as the screen turns
    if self.sheet then self.sheet:relayout() end
end

function PBUI:showMenu()
    self.menu = Menu:new {
        ui = self.ui,
        on_unavailable = notAvailable,
        open_sheet = function(kind)
            self:showSheet(kind)
        end,
        open_contents = function(tab)
            self:showContents(tab)
        end,
        -- The menu comes back after it, as the firmware's does
        open_page_selector = function()
            self:showPageSelector(function()
                self:showMenu()
            end)
        end,
        open_dictionary_mode = function()
            DictMode.enter(self.ui)
        end,
        open_panel = self.open_panel,
        open_note_mode = function()
            NoteMode.enter(self.ui, {
                open_contents = function(tab)
                    self:showContents(tab)
                end,
            })
        end,
    }
    self.menu:show()
    return true
end

-- The PocketBook's own panel (systempanel.lua), whose changes persist, or off a PocketBook the
-- plugin's copy of it (panel.lua). close closes the screen it was opened from, for the copy's
-- actions that go elsewhere.
function PBUI:showPanel(close)
    if not Options.ownPanel() and SystemPanel.open() then
        -- Its dark mode followed while it's open, not only once it's closed
        SystemNight.watch(self.ui)
        return
    end
    Panel:new({
        ui = self.ui,
        close_menu = close,
        on_unavailable = notAvailable,
    }):show()
end

--- The firmware's go to page; on_close when it's left, or the page chosen.
function PBUI:showPageSelector(on_close)
    self.page_selector = PageSelector:new { ui = self.ui, on_close = on_close }
    self.page_selector:show()
end

--- The Contents screen, on its contents tab.
function PBUI:showContents(tab)
    Contents:new({
        ui = self.ui,
        tab = tab or "contents",
        open_panel = self.open_panel,
    }):show()
end

function PBUI:showSheet(kind)
    local tabs
    if kind == "rotate" then
        tabs = { RotateTab:new(self.ui) }
    else
        tabs =
            { PageTab:new(self.ui), FontTab:new(self.ui), DisplayTab:new(self.ui, self.page_lines) }
    end
    self.sheet = Sheet:new {
        ui = self.ui,
        tabs = tabs,
        underline = kind == "rotate" and 2 or 4,
        on_close = function()
            self.sheet = nil
        end,
    }
    self.sheet:show()
end

return PBUI
