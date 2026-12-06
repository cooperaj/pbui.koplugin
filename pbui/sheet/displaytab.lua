--[[--
The Settings sheet's Display tab: switches for the page counter, the status bar, the pages
left in the chapter and the book's own page numbers, as the firmware's; then one of the
plugin's own, for KOReader's status bar.

Layout from the firmware's FullScreenSettingsViewPortrait.qml and SettingsSwitcherLine.qml.
The firmware's four are drawn by the plugin on the reading page (pagelines.lua); the book's page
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

local function rows(ui, page_lines)
    local function relayout()
        if page_lines then page_lines:relayout() end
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

--- page_lines: the reading page (pagelines.lua), laid out again when its lines change.
function DisplayTab:new(ui, page_lines)
    return setmetatable({
        id = "display",
        icon = "ci_fullscreen_txt",
        label = _("Display"),
        ui = ui,
        items = rows(ui, page_lines),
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

function DisplayTab:paintRow(bb, item, row_rect)
    local icon = Theme.icon_size
    Draw.fill(bb, row_rect.x, row_rect.y, row_rect.w, row_rect.h, Theme.WHITE)
    local is_enabled = enabled(item)
    local color = is_enabled and Theme.BLACK or Theme.GREY
    local icon_rect = Geom:new { x = dp(26), y = row_rect.y, w = icon, h = icon }
    Draw.icon(bb, item.icon, icon_rect)

    local checked = item.get()
    if self.pending and self.pending.item == item then
        checked = self.pending.on
    elseif self.look == item then
        checked = not checked
    end
    local name = checked and (is_enabled and "switch_on" or "switch_on_disabled") or "switch_off"
    local switch = Icons.widget(name)
    local switch_size = switch and switch:getSize() or Geom:new { w = 0, h = 0 }
    local switch_x = row_rect.w - dp(31) - switch_size.w
    if switch then
        switch:paintTo(bb, switch_x, row_rect.y + math.floor((icon - switch_size.h) / 2))
    end

    local text_x = icon_rect.x + icon + dp(12)
    Draw.text(
        bb,
        item.text,
        Theme.face("body"),
        Geom:new { x = text_x, y = row_rect.y, w = switch_x - dp(12) - text_x, h = icon },
        "left",
        color
    )

    Draw.fill(
        bb,
        dp(17),
        row_rect.y + row_rect.h - Theme.line,
        row_rect.w - 2 * dp(17),
        Theme.line,
        Theme.BLACK
    )
end

function DisplayTab:paintTo(bb)
    local body = self.body
    for i, item in ipairs(self.items) do
        local r = self:rowRect(i)
        if r.y + r.h > body.y and r.y < body.y + body.h then self:paintRow(bb, item, r) end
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
        local row_rect = self:rowRect(i)
        if pos:intersectWith(row_rect) and pos:intersectWith(self.body) then
            if self.pending or not enabled(item) then return nil end
            return Overlay.tapOnly(Overlay.control(self, "look", item, row_rect, function()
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
