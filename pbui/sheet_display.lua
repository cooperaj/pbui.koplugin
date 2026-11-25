--[[--
The Settings sheet's Display tab: switches for the page counter, the status bar, the pages
left in the chapter and the book's own page numbers.

Layout from the firmware's FullScreenSettingsViewPortrait.qml and SettingsSwitcherLine.qml.
The page counter and the pages left are items of KOReader's status bar (its footer); the
status bar is the firmware's, drawn over the page by the plugin; the page numbers are the
book's page map, greyed out when it has none.
]]

local Geom = require("ui/geometry")
local _ = require("gettext")

local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Options = require("pbui/options")
local Theme = require("pbui/theme")

local dp = Theme.dp
local hit = require("pbui/sheet").hit

local DisplayTab = {}
DisplayTab.__index = DisplayTab

local function rows(ui)
    return {
        {
            icon = "bp_display_pages", text = _("Pages"),
            get = function() return Options.footerItem(ui, "page_progress") end,
            set = function(on) Options.setFooterItem(ui, "page_progress", on) end,
        },
        {
            icon = "bp_dicplay_status_bar", text = _("Status Bar"),
            get = function() return Options.statusBar() end,
            set = function(on) Options.setStatusBar(on) end,
        },
        {
            icon = "bp_pages_till_the_end_of_chapter", text = _("Pages left until the end of chapter"),
            get = function() return Options.footerItem(ui, "pages_left") end,
            set = function(on) Options.setFooterItem(ui, "pages_left", on) end,
        },
        {
            icon = "bp_paging_method", text = _("Built-in page numbering"),
            enabled = function() return Options.hasPageMap(ui) end,
            get = function() return Options.pageLabels(ui) end,
            set = function(on) Options.setPageLabels(ui, on) end,
        },
    }
end

function DisplayTab:new(ui)
    return setmetatable({
        id = "display",
        icon = "ci_fullscreen_txt",
        label = _("Display"),
        ui = ui,
        items = rows(ui),
    }, self)
end

function DisplayTab:layout(body)
    self.body = body
    local icon = Theme.icon_size
    local row_h = icon + dp(2.7) + Theme.line
    for i, item in ipairs(self.items) do
        item.rect = Geom:new{ x = 0, y = body.y + (i - 1) * row_h, w = body.w, h = row_h }
    end
end

local function enabled(item)
    return not item.enabled or item.enabled()
end

function DisplayTab:paintRow(bb, item)
    local r = item.rect
    local icon = Theme.icon_size
    bb:paintRect(r.x, r.y, r.w, r.h, Theme.WHITE)
    local on = enabled(item)
    local color = on and Theme.BLACK or Theme.GREY
    local icon_rect = Geom:new{ x = dp(26), y = r.y, w = icon, h = icon }
    Draw.icon(bb, item.icon, icon_rect)

    local checked = item.get()
    if self.pending and self.pending.item == item then checked = self.pending.on end
    local name = checked and (on and "switch_on" or "switch_on_disabled") or "switch_off"
    local switch = Icons.widget(name)
    local sw = switch and switch:getSize() or Geom:new{ w = 0, h = 0 }
    local sx = r.w - dp(31) - sw.w
    if switch then switch:paintTo(bb, sx, r.y + math.floor((icon - sw.h) / 2)) end

    local tx = icon_rect.x + icon + dp(12)
    Draw.text(bb, item.text, Theme.face("body"), Geom:new{ x = tx, y = r.y, w = sx - dp(12) - tx, h = icon }, "left", color)

    bb:paintRect(dp(17), r.y + r.h - Theme.line, r.w - 2 * dp(17), Theme.line, Theme.BLACK)
end

function DisplayTab:paintTo(bb)
    for _, item in ipairs(self.items) do
        self:paintRow(bb, item)
    end
end

function DisplayTab:onTap(pos)
    for _, item in ipairs(self.items) do
        if hit(item.rect, pos) then
            if self.pending or not enabled(item) then return end
            -- The switch first, then the change. One switch can turn another off (see
            -- Options.setFooterItem), so all of them are redrawn after.
            local on = not item.get()
            self.pending = { item = item, on = on }
            self.sheet:press(item.rect, function()
                item.set(on)
                self.pending = nil
                self.sheet:redraw(self.body)
            end)
            return
        end
    end
end

return DisplayTab
