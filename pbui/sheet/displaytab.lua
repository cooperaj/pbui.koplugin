--[[--
The Settings sheet's Display tab: switches for the page counter, the status bar, the pages
left in the chapter and the book's own page numbers, as the firmware's; then one of the
plugin's own, for KOReader's status bar.

Layout from the firmware's FullScreenSettingsViewPortrait.qml and SettingsSwitcherLine.qml.
The firmware's four are drawn by the plugin on the reading page (pageoverlay.lua); the book's page
numbers are its page map, greyed out when it has none. KOReader's status bar (its footer,
with whatever it's set to show in KOReader's own menu) is off unless turned on here. Five
rows don't fit, so the list scrolls with the finger and has a scroll bar, as the font list
does.
]]

local Geom = require("ui/geometry")
local _ = require("gettext")

local DragScroll = require("pbui/widgets/dragscroll")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local ScrollList = require("pbui/widgets/scrolllist")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local DisplayTab = Overlay.withTargets(ScrollList.into {})
DisplayTab.__index = DisplayTab

local function rows(ui, page)
    local function relayout()
        if page then page:relayout() end
    end
    return {
        {
            icon = "bp_display_pages",
            text = _("Pages"),
            get = Options.pages,
            set = function(on)
                Options.setPages(on)
                relayout()
            end,
        },
        {
            icon = "bp_dicplay_status_bar",
            text = _("Status Bar"),
            get = Options.statusBar,
            set = function(on)
                Options.setStatusBar(on)
                relayout()
            end,
        },
        {
            icon = "bp_pages_till_the_end_of_chapter",
            text = _("Pages left until the end of chapter"),
            get = Options.pagesLeft,
            set = function(on)
                Options.setPagesLeft(on)
                relayout()
            end,
        },
        {
            icon = "bp_paging_method",
            text = _("Built-in page numbering"),
            enabled = function()
                return Options.hasPageMap(ui)
            end,
            get = function()
                return Options.pageLabels(ui)
            end,
            set = function(on)
                Options.setPageLabels(ui, on)
            end,
        },
        {
            icon = "pbui_koreader_status_bar",
            text = _("KOReader status bar"),
            get = Options.koreaderFooter,
            set = function(on)
                Options.setKoreaderFooter(ui, on)
            end,
        },
    }
end

--- page: the reading page (pageoverlay.lua), laid out again when its lines change.
function DisplayTab:new(ui, page)
    return setmetatable({
        id = "display",
        icon = "ci_fullscreen_txt",
        label = _("Display"),
        ui = ui,
        items = rows(ui, page),
    }, self)
end

function DisplayTab:layout(body)
    self.body = body
    self.row_h = Theme.icon_size + dp(2.7) + Theme.line
    if not self.scroll then
        self.scroll = DragScroll:new {
            area = function()
                return self.body
            end,
            height = function()
                return #self.items * self.row_h
            end,
            redraw = function(mode)
                self.sheet:redraw(self.body, mode)
            end,
        }
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
end

-- Rows cut off at the top run up under the tabs, which the sheet draws after
function DisplayTab:rowRect(i)
    return Geom:new {
        x = 0,
        y = self.body.y + (i - 1) * self.row_h - self.scroll.offset,
        w = self.body.w,
        h = self.row_h,
    }
end

local function enabled(item)
    return not item.enabled or item.enabled()
end

function DisplayTab:paintRow(bb, item, r)
    local icon = Theme.icon_size
    Draw.fill(bb, r.x, r.y, r.w, r.h, Theme.WHITE)
    local on = enabled(item)
    local color = on and Theme.BLACK or Theme.GREY
    local icon_rect = Geom:new { x = dp(26), y = r.y, w = icon, h = icon }
    Draw.icon(bb, item.icon, icon_rect)

    local checked = item.get()
    if self.pending and self.pending.item == item then
        checked = self.pending.on
    elseif self.look == item then
        checked = not checked
    end
    local name = checked and (on and "switch_on" or "switch_on_disabled") or "switch_off"
    local switch = Icons.widget(name)
    local sw = switch and switch:getSize() or Geom:new { w = 0, h = 0 }
    local sx = r.w - dp(31) - sw.w
    if switch then switch:paintTo(bb, sx, r.y + math.floor((icon - sw.h) / 2)) end

    local tx = icon_rect.x + icon + dp(12)
    Draw.text(
        bb,
        item.text,
        Theme.face("body"),
        Geom:new { x = tx, y = r.y, w = sx - dp(12) - tx, h = icon },
        "left",
        color
    )

    Draw.fill(bb, dp(17), r.y + r.h - Theme.line, r.w - 2 * dp(17), Theme.line, Theme.BLACK)
end

function DisplayTab:paintTo(bb)
    local b = self.body
    for i, item in ipairs(self.items) do
        local r = self:rowRect(i)
        if r.y + r.h > b.y and r.y < b.y + b.h then self:paintRow(bb, item, r) end
    end
    -- So it's plain there's more below, as in the font list
    self.scroll:paintBar(bb)
end

--- The control under pos (Overlay.control): a row's switch, which shows turned (self.look)
--- while pressed and is tap only, as a drag to scroll starts on one. The rows are where the
--- list has scrolled to, so not targets.
function DisplayTab:controlAt(pos)
    if self.scroll.dragging then return nil end
    for i, item in ipairs(self.items) do
        local r = self:rowRect(i)
        if pos:intersectWith(r) and pos:intersectWith(self.body) then
            if self.pending or not enabled(item) then return nil end
            return Overlay.tapOnly(Overlay.control(self, "look", item, r, function()
                -- The switch first, then the change, which may lay the book out again
                local on = not item.get()
                self.pending = { item = item, on = on }
                item.set(on)
                self.pending = nil
                self.sheet:redraw(self.body)
            end))
        end
    end
end

return DisplayTab
