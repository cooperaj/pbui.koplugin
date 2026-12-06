--[[--
The reading page's own lines, as the firmware's reader draws them over the book: the system
status bar along the top (Display > Status Bar), and at the bottom the page counter,
"7 / 194", with "174 pages to next chapter" under it (Display > Pages, Pages left until
the end of chapter). The text makes room for them, as it does in the firmware.

A view module of KOReader's reader view, so it's drawn with every page. The room comes from
the book's margins: the plugin adds its lines' height to what KOReader asks for, so the
margins the user set stay as they were. That only works for reflowable books (CRE); on
others the lines are drawn over the page.

The page line is the firmware's Pager.qml: in the bottom dp(42), the counter's " / " in the
middle; alone, it's centred in the strip; with the pages left, the counter sits dp(19) from
the bottom and the pages left dp(2) from it. KOReader's own status bar, when it's shown,
stays along the bottom with these above it.

The status bar's handle opens the system panel, as it does from the menu; the rest of the
bar takes taps so they don't turn the page. Its clock is redrawn every minute.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")
local T = require("ffi/util").template

local Draw = require("pbui/base/draw")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Patch = require("pbui/base/patch")
local StatusBar = require("pbui/reader/statusbar")
local TapZones = require("pbui/base/tapzones")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local PageOverlay = {}
PageOverlay.__index = PageOverlay

--- ui: the ReaderUI. open_panel: opens the system panel.
function PageOverlay:new(o)
    o = setmetatable(o, self)
    o.tickClock = function()
        o:onClockTick()
    end
    return o
end

-- Sizes ---------------------------------------------------------------------------------

function PageOverlay:topHeight()
    if not Options.statusBar() then return 0 end
    return Theme.status_bar_height + Theme.line
end

function PageOverlay:bottomHeight()
    if not (Options.pages() or Options.pagesLeft()) then return 0 end
    return Theme.pager_height
end

-- KOReader's footer, when it's shown, keeps the very bottom
function PageOverlay:koreaderFooterHeight()
    local view = self.ui.view
    if view and view.footer_visible and view.footer then return view.footer:getHeight() end
    return 0
end

-- The margins ---------------------------------------------------------------------------

--- From now on, the book's margins leave room for the lines. Once, before it's laid out.
function PageOverlay:hookMargins()
    local doc = self.ui.document
    if not self.ui.rolling or not doc or not doc.setPageMargins then return end
    self.hooked = true
    Patch.wrap(doc, "setPageMargins", function(original, d, left, top, right, bottom)
        return original(d, left, top + self:topHeight(), right, bottom + self:bottomHeight())
    end)
end

--- After a Display switch: the book laid out again for the lines, and redrawn.
function PageOverlay:relayout()
    self:applyStatusBarSetting()
    -- The margin presets depend on these lines: one in effect is set again, which lays
    -- the book out itself
    if Options.refreshPresets(self.ui) then return end
    if self.hooked and self.ui.typeset and self.ui.typeset.unscaled_margins then
        self.ui:handleEvent(Event:new("SetPageMargins", self.ui.typeset.unscaled_margins))
    else
        UIManager:setDirty(self.ui.view.dialog, "partial")
    end
end

-- The counter, and its total: the book's own page numbers when it has them and they're on
function PageOverlay:counter()
    local ui = self.ui
    if Options.pageLabels(ui) then
        local label = ui.pagemap:getCurrentPageLabel(true)
        local last = ui.pagemap:getLastPageLabel(true)
        if label and last then return label, last end
    end
    return tostring(ui:getCurrentPage()), tostring(ui.document:getPageCount())
end

function PageOverlay:pagesLeftText()
    local ui = self.ui
    local page = ui:getCurrentPage()
    local left = ui.toc and ui.toc:getChapterPagesLeft(page)
    if not left then left = ui.document:getPageCount() - page end
    return T(_.ngettext("%1 page to next chapter", "%1 pages to next chapter", left), left)
end

-- Text whose bottom sits at bottom, centred on cx. Qt's bottom-aligned text sits dp(2.3)
-- lower than KOReader's text box, as in the menu's page number.
local function textAt(bb, text, face, center_x, bottom, align)
    local text_widget = TextWidget:new { text = text, face = face }
    local size = text_widget:getSize()
    local x = center_x - math.floor(size.w / 2)
    if align == "right" then
        x = center_x - size.w
    elseif align == "left" then
        x = center_x
    end
    text_widget:paintTo(bb, x, bottom - size.h + dp(2.3))
    text_widget:free()
    return size
end

function PageOverlay:paintPager(bb, x, y, w, h)
    local pages, left = Options.pages(), Options.pagesLeft()
    if not (pages or left) then return end
    local strip_h = Theme.pager_height
    local bottom = y + h - self:koreaderFooterHeight()
    local strip_y = bottom - strip_h
    Draw.fill(bb, x, strip_y, w, strip_h, Theme.WHITE)
    local center_x = x + math.floor(w / 2)

    local counter_face = Theme.face("body_small")
    local left_face = Theme.facePoints(7)
    if pages then
        local line_h = Theme.lineHeight("body_small")
        local counter_bottom = left and bottom - dp(19)
            or strip_y + math.floor((strip_h + line_h) / 2)
        -- " / " in the middle, the page before it and the total after it
        local current, total = self:counter()
        local sep = textAt(bb, " / ", counter_face, center_x, counter_bottom)
        local half = math.floor(sep.w / 2)
        textAt(bb, current, counter_face, center_x - half, counter_bottom, "right")
        textAt(bb, total, counter_face, center_x + sep.w - half, counter_bottom, "left")
    end
    if left then
        local left_bottom
        if pages then
            left_bottom = bottom - dp(2)
        else
            left_bottom = strip_y + math.floor((strip_h + Theme.faceLineHeight(left_face)) / 2)
        end
        textAt(bb, self:pagesLeftText(), left_face, center_x, left_bottom)
    end
end

function PageOverlay:paintTo(bb, x, y)
    local w, h = Screen:getWidth(), Screen:getHeight()
    if Options.statusBar() then
        if not self.status_bar or self.status_bar.width ~= w then
            self.status_bar = StatusBar:new { width = w, owner = self.ui }
        end
        self.status_bar:paintTo(bb, x, y)
    end
    self:paintPager(bb, x, y, w, h)
end

-- The status bar's taps and clock -------------------------------------------------------

function PageOverlay:statusBarRect()
    return Geom:new { x = 0, y = 0, w = Screen:getWidth(), h = self:topHeight() }
end

--- Registers or removes the bar's tap zone and clock to match the setting.
function PageOverlay:applyStatusBarSetting()
    local ui = self.ui
    if Options.statusBar() then
        local h = self:topHeight()
        ui:registerTouchZones {
            {
                id = "pbui_status_bar_tap",
                ges = "tap",
                screen_zone = {
                    ratio_x = 0,
                    ratio_y = 0,
                    ratio_w = 1,
                    ratio_h = h / Screen:getHeight(),
                },
                overrides = TapZones.ids(
                    TapZones.PAGE_TURNS,
                    TapZones.CONFIG_MENUS,
                    "readermenu_tap",
                    "readermenu_ext_tap"
                ),
                handler = function(ges)
                    return self:onStatusBarTap(ges)
                end,
            },
        }
        self:scheduleClock()
    else
        if ui.unRegisterTouchZones then
            ui:unRegisterTouchZones { { id = "pbui_status_bar_tap" } }
        end
        UIManager:unschedule(self.tickClock)
    end
end

-- The bar's handle as a hit area, from the screen's top down to its bottom (the tap zone
-- starts there): made once for a screen width, half open (Overlay.halfOpen).
function PageOverlay:handleHit()
    local w = Screen:getWidth()
    if not self.handle_hit or self.handle_hit_width ~= w then
        local bar = self.status_bar
        if not bar or bar.width ~= w then bar = StatusBar:new { width = w } end
        local handle = bar:getHandleArea()
        self.handle_hit = Overlay.halfOpen(
            Geom:new { x = handle.x, y = 0, w = handle.w, h = handle.y + handle.h }
        )
        self.handle_hit_width = w
    end
    return self.handle_hit
end

function PageOverlay:onStatusBarTap(ges)
    if ges.pos:intersectWith(self:handleHit()) and self.open_panel then self.open_panel() end
    return true
end

-- At the start of the next minute
function PageOverlay:scheduleClock()
    UIManager:unschedule(self.tickClock)
    local now = os.time()
    UIManager:scheduleIn(60 - now % 60 + 0.5, self.tickClock)
end

function PageOverlay:onClockTick()
    self:repaintStatusBar()
    self:scheduleClock()
end

--- Repaints the status bar alone (the clock, the Wi-Fi icon)
function PageOverlay:repaintStatusBar()
    if not Options.statusBar() then return end
    local view = self.ui.view
    if view and view.dialog then
        UIManager:setDirty(view.dialog, function()
            return "ui", self:statusBarRect()
        end)
    end
end

function PageOverlay:free()
    UIManager:unschedule(self.tickClock)
end

return PageOverlay
