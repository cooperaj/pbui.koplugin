--[[--
The reading page's own lines: system status bar, page counter, pages left in the chapter.
Reproduces Pager.qml; `reading-page`, `reading-page-statusbar`.
Room comes from the margins, so only reflowable (CRE) books get it; others, lines over the page.
Detail: SilverBullet Projects/pbui/Stock reader (Reading page)
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local T = require("ffi/util").template

local Draw = require("pbui/base/draw")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Patch = require("pbui/base/patch")
local StatusBar = require("pbui/reader/statusbar")
local TapZones = require("pbui/base/tapzones")
local Theme = require("pbui/base/theme")
local _ = require("pbui/base/l10n")
local N_ = _.ngettext

local dp = Theme.dp

local PageLines = {}
PageLines.__index = PageLines

--- ui: the ReaderUI. open_panel: opens the system panel.
function PageLines:new(o)
    o = setmetatable(o, self)
    o.tickClock = function()
        o:onClockTick()
    end
    return o
end

function PageLines:topHeight()
    if not Options.statusBar() then return 0 end
    return Theme.status_bar_height + Theme.line
end

function PageLines:bottomHeight()
    if not (Options.pages() or Options.pagesLeft()) then return 0 end
    return Theme.pager_height
end

-- KOReader's footer, when it's shown, keeps the very bottom
function PageLines:koreaderFooterHeight()
    local view = self.ui.view
    if view and view.footer_visible and view.footer then return view.footer:getHeight() end
    return 0
end

--- From now on, the book's margins leave room for the lines. Once, before it's laid out.
function PageLines:hookMargins()
    local doc = self.ui.document
    if not self.ui.rolling or not doc or not doc.setPageMargins then return end
    self.hooked = true
    Patch.wrap(doc, "setPageMargins", function(original, d, left, top, right, bottom)
        return original(d, left, top + self:topHeight(), right, bottom + self:bottomHeight())
    end)
end

--- After a Display switch: the book laid out again for the lines, and redrawn.
function PageLines:relayout()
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

--- A page's number as the reader shows it everywhere: with the book's own page numbers on, the
--- last of them at or before that page (as KOReader's getPageMapCurrentPageLabel); otherwise
--- the page's number.
function PageLines.label(ui, page)
    if ui.rolling and Options.pageLabels(ui) then
        local label
        for _index, entry in ipairs(ui.document:getPageMap() or {}) do
            if entry.page > page then break end
            label = entry.label
        end
        if label then return ui.pagemap:cleanPageLabel(label) end
    end
    return tostring(page)
end

--- The page a number typed by the reader means, numbered as PageLines.label does: a label's
--- page, or for a number the book hasn't got, the nearest numbered label's before it (so past
--- the end, the last's); otherwise the page, held within the book. Nil if there's no such page.
function PageLines.pageOf(ui, text)
    if ui.rolling and Options.pageLabels(ui) then
        local _index, exact = ui.pagemap:getPageLabelProps(text)
        if exact then return exact end
        local wanted = tonumber(text)
        local best, page
        for _i, entry in ipairs(wanted and ui.document:getPageMap() or {}) do
            local n = tonumber(ui.pagemap:cleanPageLabel(entry.label))
            if n and n <= wanted and (not best or n > best) then
                best, page = n, entry.page
            elseif n and not best and not page then
                page = entry.page -- before the first number: its page
            end
        end
        return page
    end
    local number = tonumber(text)
    return number and math.max(1, math.min(ui.document:getPageCount(), number))
end

--- The last page's number, as PageLines.label numbers pages.
function PageLines.lastLabel(ui)
    if ui.rolling and Options.pageLabels(ui) then
        local last = ui.pagemap:getLastPageLabel(true)
        if last then return last end
    end
    return tostring(ui.document:getPageCount())
end

function PageLines:counter()
    local ui = self.ui
    return PageLines.label(ui, ui:getCurrentPage()), PageLines.lastLabel(ui)
end

function PageLines:pagesLeftText()
    local ui = self.ui
    local page = ui:getCurrentPage()
    local left = ui.toc and ui.toc:getChapterPagesLeft(page)
    if not left then left = ui.document:getPageCount() - page end
    return T(N_("%1 page to next chapter", "%1 pages to next chapter", left), left)
end

-- Text whose bottom sits at bottom, centred on cx. Qt's bottom-aligned text sits dp(2.3)
-- lower than KOReader's text box, as in the menu's page number.
local function textAt(bb, text, face, center_x, bottom, align)
    local text_widget = TextWidget:new(Draw.ownDirection { text = text, face = face })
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

function PageLines:paintPager(bb, x, y, w, h)
    local pages, left = Options.pages(), Options.pagesLeft()
    self.counter_hit = nil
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
        local current, total = self:counter()
        local sep = textAt(bb, " / ", counter_face, center_x, counter_bottom)
        local half = math.floor(sep.w / 2)
        local current_w =
            textAt(bb, current, counter_face, center_x - half, counter_bottom, "right").w
        local total_w =
            textAt(bb, total, counter_face, center_x + sep.w - half, counter_bottom, "left").w
        -- As Pager.qml's MouseArea: the numbers across, the strip's height
        self.counter_hit = Overlay.halfOpen(Geom:new {
            x = center_x - half - current_w,
            y = strip_y,
            w = current_w + sep.w + total_w,
            h = strip_h,
        })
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

--- Whether pos is on the page counter, as last drawn.
function PageLines:onCounter(pos)
    return self.counter_hit ~= nil and pos:intersectWith(self.counter_hit)
end

function PageLines:paintTo(bb, x, y)
    local w, h = Screen:getWidth(), Screen:getHeight()
    if Options.statusBar() then
        if not self.status_bar or self.status_bar.width ~= w then
            self.status_bar = StatusBar:new { width = w, owner = self.ui }
        end
        self.status_bar:paintTo(bb, x, y)
    end
    self:paintPager(bb, x, y, w, h)
end

function PageLines:statusBarRect()
    return Geom:new { x = 0, y = 0, w = Screen:getWidth(), h = self:topHeight() }
end

--- Registers or removes the bar's tap zone and clock to match the setting.
function PageLines:applyStatusBarSetting()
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
function PageLines:handleHit()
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

function PageLines:onStatusBarTap(ges)
    if ges.pos:intersectWith(self:handleHit()) and self.open_panel then self.open_panel() end
    return true
end

-- At the start of the next minute
function PageLines:scheduleClock()
    UIManager:unschedule(self.tickClock)
    local now = os.time()
    UIManager:scheduleIn(60 - now % 60 + 0.5, self.tickClock)
end

function PageLines:onClockTick()
    self:repaintStatusBar()
    self:scheduleClock()
end

--- Repaints the status bar alone (the clock, the Wi-Fi icon)
function PageLines:repaintStatusBar()
    if not Options.statusBar() then return end
    local view = self.ui.view
    if view and view.dialog then
        UIManager:setDirty(view.dialog, function()
            return "ui", self:statusBarRect()
        end)
    end
end

function PageLines:free()
    UIManager:unschedule(self.tickClock)
end

return PageLines
