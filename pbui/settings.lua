--[[--
KOReader's settings, laid out as the firmware's Settings app: the status bar, a "SETTINGS"
header, a breadcrumb bar on pages below the first, and rows with an icon, a label and, on
the right, "..." for a page of its own, a switch, or the current value.

The first page has a row for each of KOReader's main menu tabs; the pages under them are
that menu's items, so every one of KOReader's settings is here. The firmware's header has a
home button and no way back to the book; this one has a back chevron that returns to it.

The Settings app isn't Qt, so its layout was measured from captures of the Era Color.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("gettext")
local Screen = Device.screen

local Choice = require("pbui/choice")
local DragScroll = require("pbui/dragscroll")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local PageButtons = require("pbui/pagebuttons")
local StatusBar = require("pbui/statusbar")
local Theme = require("pbui/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

-- KOReader's main menu tabs, by their icons, as rows of the first page
local TABS = {
    ["appbar.navigation"] = { title = _("Navigation"), icon = "list_menu" },
    ["appbar.typeset"] = { title = _("Document"), icon = "ci_font_settings" },
    ["appbar.settings"] = { title = _("Settings"), icon = "ci_panel_config" },
    ["appbar.tools"] = { title = _("Tools"), icon = "ci_widget_settings" },
    ["appbar.search"] = { title = _("Search"), icon = "search" },
    ["appbar.filebrowser"] = { title = _("File browser"), icon = "e3_menu_file" },
    ["appbar.menu"] = { title = _("KOReader"), icon = "ci_menu" },
}

local Settings = InputContainer:extend{
    name = "pbui_settings",
    ui = nil,
}

function Settings:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    self.covers_fullscreen = true
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        Pan = { GestureRange:new{ ges = "pan", range = self.dimen } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = self.dimen } },
        HoldPan = { GestureRange:new{ ges = "hold_pan", range = self.dimen } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
    }
    if Device:hasKeys() then
        self.key_events = {
            Back = { { Device.input.group.Back } },
            NextPage = { { Device.input.group.PgFwd } },
            PrevPage = { { Device.input.group.PgBack } },
        }
    end
    -- The firmware's Settings shows the panel's handle too; here it would only lead back
    -- to where the settings were opened from, so it's left out
    self.status_bar = StatusBar:new{ width = w, show_handle = false }
    self.pages = { self:rootPage() }
    -- What KOReader's menu callbacks are given as their menu, to refresh or close it
    self.touchmenu = self:makeTouchMenu()
    self:layout()
    -- The list follows the finger (see dragscroll.lua); each page keeps its own place
    self.scroll = DragScroll:new{
        area = function() return self:listArea() end,
        height = function() return self:contentHeight() end,
        redraw = function(mode)
            self:page().offset = self.scroll.offset
            self:redraw(mode, self:listArea())
        end,
    }
end

function Settings:rootPage()
    local menu = self.ui.menu
    if not menu.tab_item_table then menu:setUpdateItemTable() end
    local items = {}
    for _i, tab in ipairs(menu.tab_item_table) do
        local info = TABS[tab.icon] or { title = tab.icon }
        local item = { text = info.title, pbui_icon = info.icon }
        if tab.callback then
            -- The file browser tab is an action, not a page
            item.callback = tab.callback
        else
            item.sub_item_table = tab
        end
        table.insert(items, item)
    end
    if Settings.canOpenDeviceSettings() then
        table.insert(items, {
            text = _("Device settings"),
            -- The gear the firmware's panel opens its Settings with
            pbui_icon = "desktop_app_settings",
            callback = function() Settings.openDeviceSettings() end,
        })
    end
    return { title = _("Settings"), items = items, offset = 0 }
end

-- The device's own Settings app, which runs beside KOReader as the firmware's apps do
local SETTINGS_APP = "/ebrmain/bin/settings.app"

function Settings.canOpenDeviceSettings()
    if not Device:isPocketBook() then return false end
    local ok, supported = pcall(function()
        return require("ffi/inkview").MultitaskingSupported() ~= 0
    end)
    return ok and supported and require("util").pathExists(SETTINGS_APP)
end

function Settings.openDeviceSettings()
    -- As KOReader opens the device's browser (PocketBook:openLink)
    require("ffi/inkview").OpenBook(SETTINGS_APP, "", 0)
end

function Settings:layout()
    local w = self.dimen.w
    local header_y = Theme.status_bar_height + Theme.line
    -- The Settings app's header is the shared controls' height, a pixel less than the reader's
    self.header = Geom:new{ x = 0, y = header_y, w = w, h = Theme.status_bar_height_panel }
    local icon = Theme.icon_size
    self.back_rect = Geom:new{ x = fd(18), y = header_y + math.floor((self.header.h - icon) / 2), w = icon, h = icon }
    self.header_line_y = header_y + self.header.h
    self.crumb_h = dp(46) -- with its line; a pixel's gap follows it
    self.row_h = fd(103)
end

function Settings:page()
    return self.pages[#self.pages]
end

function Settings:listArea()
    local top = self.header_line_y + 1
    if #self.pages > 1 then top = top + self.crumb_h + 1 end
    return Geom:new{ x = 0, y = top, w = self.dimen.w, h = self.dimen.h - top }
end

-- Menu items --------------------------------------------------------------------------------

local function itemText(item)
    local text = item.text_func and item.text_func() or item.text
    return text or ""
end

local function itemEnabled(item)
    if item.enabled_func then return item.enabled_func() ~= false end
    return item.enabled ~= false
end

local function itemChecked(item)
    if item.checked_func then return item.checked_func() and true or false end
    return item.checked and true or false
end

local function hasPage(item)
    return item.sub_item_table ~= nil or item.sub_item_table_func ~= nil
end

local function itemValue(item)
    local v = item.mandatory_func and item.mandatory_func() or item.mandatory
    if v ~= nil then return tostring(v) end
end

-- KOReader's menus hide items it marks as hidden for this device or state
local function visibleItems(items)
    local list = {}
    for _i, item in ipairs(items) do
        local hidden = item.hidden_func and item.hidden_func() or item.hidden
        if not hidden and (item.text or item.text_func) then table.insert(list, item) end
    end
    return list
end

function Settings:visibleCount()
    return #visibleItems(self:page().items)
end

-- The rows, and when they don't fit, room after them for the page buttons, so the last row
-- can scroll clear of them
function Settings:contentHeight()
    local rows = self:visibleCount() * self.row_h
    local area = self:listArea()
    if rows > area.h then rows = rows + PageButtons:new(area).h end
    return rows
end

-- Painting ------------------------------------------------------------------------------

function Settings:paintHeader(bb)
    local w = self.dimen.w
    self.status_bar:paintTo(bb, 0, 0)
    Draw.fill(bb, 0, self.header.y, w, self.header.h, Theme.WHITE)
    Draw.icon(bb, self.pressed == "back" and "back_inv" or "back", self.back_rect)
    Draw.text(bb, _("Settings"):upper(), Theme.face("body"), self.header)
    Draw.fill(bb, 0, self.header_line_y, w, Theme.line, Theme.BLACK)
end

-- "··· › Page › Page ›": the first crumb goes back to the top, the others to their page.
-- When they don't all fit, the nearest ones show.
function Settings:paintCrumbs(bb)
    local y = self.header_line_y + 1
    local h = self.crumb_h - 1
    local w = self.dimen.w
    Draw.fill(bb, 0, y, w, h, Theme.WHITE)
    Draw.fill(bb, 0, y + h, w, Theme.line, Theme.BLACK)
    -- And the pixel's gap under the line: nothing else draws it, so rows scrolled up past
    -- the list's top would leave their marks there
    Draw.fill(bb, 0, y + h + Theme.line, w, 1, Theme.WHITE)
    self.crumbs = {}
    local divider = Icons.widget("pbui_crumb_divider")
    local divider_w = divider and divider:getSize().w or dp(9)
    local face = Theme.face("body")
    local root_w = fd(117) -- the dots' area, up to the first divider
    local x = 0
    local function addDivider()
        if divider then divider:paintTo(bb, x, y + math.floor((h - divider:getSize().h) / 2)) end
        x = x + divider_w
    end
    Draw.icon(bb, "pbui_crumb_root", Geom:new{ x = 0, y = y, w = root_w, h = h })
    table.insert(self.crumbs, { level = 1, rect = Geom:new{ x = 0, y = y, w = root_w, h = h } })
    x = root_w
    addDivider()
    -- Which pages fit, from the current one back
    local pad_l, pad_r = dp(18), fd(24)
    local avail = w - x
    local first = #self.pages
    local used = 0
    for i = #self.pages, 2, -1 do
        local tw = Draw.textWidth(self.pages[i].title, face) + pad_l + pad_r + divider_w
        if used + tw > avail and i < #self.pages then break end
        used = used + tw
        first = i
    end
    for i = first, #self.pages do
        local title = self.pages[i].title
        local tw = math.min(Draw.textWidth(title, face), w - x - pad_l - pad_r - divider_w)
        local rect = Geom:new{ x = x + pad_l, y = y, w = tw, h = h }
        Draw.text(bb, title, face, rect, "left")
        table.insert(self.crumbs, { level = i, rect = Geom:new{ x = x, y = y, w = tw + pad_l + pad_r, h = h } })
        x = x + pad_l + tw + pad_r
        addDivider()
    end
end

function Settings:rowRects()
    local area = self:listArea()
    local page = self:page()
    local rows = {}
    for i, item in ipairs(page.visible) do
        local y = area.y + (i - 1) * self.row_h - self.scroll.offset
        if y + self.row_h > area.y and y < area.y + area.h then
            table.insert(rows, { item = item, index = i, rect = Geom:new{ x = 0, y = y, w = area.w, h = self.row_h } })
        end
    end
    return rows
end

function Settings:paintRow(bb, row, has_icons)
    local item, r = row.item, row.rect
    local w = r.w
    local body_h = r.h - 1
    local enabled = itemEnabled(item)
    local color = enabled and Theme.BLACK or Theme.GREY
    local icon = Theme.icon_size
    if item.pbui_icon then
        Draw.icon(bb, item.pbui_icon, Geom:new{ x = fd(51), y = r.y, w = icon, h = body_h })
    end
    local text_x = has_icons and fd(152) or fd(76)
    local right = w - fd(70)

    -- On the right: the page's "...", a switch or the value
    local right_w = 0
    if hasPage(item) then
        right_w = Draw.text(bb, "…", Theme.face("body"), Geom:new{ x = right - dp(40), y = r.y, w = dp(40) + dp(1.8), h = body_h }, "right", color).w
    elseif (item.checked_func or item.checked ~= nil) and not item.radio then
        local name = itemChecked(item) and (enabled and "switch_on" or "switch_on_disabled") or "switch_off"
        local sw = Icons.widget(name)
        if sw then
            local s = sw:getSize()
            sw:paintTo(bb, right - s.w, r.y + math.floor((body_h - s.h) / 2))
            right_w = s.w
        end
    elseif item.radio then
        local name = itemChecked(item) and "radiobtn_checked" or "radiobtn"
        Draw.icon(bb, name, Geom:new{ x = right - icon, y = r.y, w = icon, h = body_h })
        right_w = icon
    end
    local value = itemValue(item)
    if value and right_w == 0 then
        right_w = Draw.text(bb, value, Theme.face("body_small"), Geom:new{ x = text_x, y = r.y, w = right - text_x, h = body_h }, "right", color).w
    end

    local gap = right_w > 0 and dp(10) or 0
    Draw.text(bb, itemText(item), Theme.face("body"), Geom:new{ x = text_x, y = r.y, w = right - right_w - gap - text_x, h = body_h }, "left", color)

    -- The row's dotted line
    local side = dp(25.3)
    Draw.dottedLine(bb, side, r.y + body_h, w - 2 * side, Theme.BLACK)

    if self.pressed_row == row.index then
        -- Only while pressed, redrawn a moment later (draw.lua, "Two device pitfalls", 2)
        bb:invertRect(0, r.y, w, body_h)
    end
end

function Settings:paintList(bb)
    local area = self:listArea()
    Draw.fill(bb, area.x, area.y, area.w, area.h, Theme.WHITE)
    local page = self:page()
    local has_icons = false
    for _i, item in ipairs(page.visible) do
        if item.pbui_icon then has_icons = true end
    end
    for _i, row in ipairs(self:rowRects()) do
        self:paintRow(bb, row, has_icons)
    end
    -- Page buttons and the scroll bar, when the rows don't all fit. The bar stops above
    -- the buttons.
    self.page_buttons = nil
    if self:contentHeight() > area.h then
        self.page_buttons = PageButtons:new(area)
        self.page_buttons:paintTo(bb, self.pressed_page)
        local bar_area = Geom:new{ x = area.x, y = area.y, w = area.w, h = area.h - self.page_buttons.h }
        self.scroll:paintBar(bb, bar_area)
    end
end

function Settings:paintTo(bb, x, y)
    local page = self:page()
    page.visible = visibleItems(page.items)
    -- The list first: rows scrolled up past its top go under the header
    self:paintList(bb)
    self:paintHeader(bb)
    if #self.pages > 1 then self:paintCrumbs(bb) end
end

-- Showing and closing -------------------------------------------------------------------

function Settings:show()
    UIManager:show(self, "ui")
end

function Settings:redraw(mode, rect)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.dimen end)
end

--- Back to the book.
function Settings:close()
    self.scroll:cancel()
    UIManager:close(self, "ui")
end

function Settings:openPage(item)
    local sub = item.sub_item_table_func and item.sub_item_table_func() or item.sub_item_table
    if not sub or #sub == 0 then return end
    self:switchPage(function()
        table.insert(self.pages, { title = itemText(item), items = sub, offset = 0 })
    end)
    self:redraw()
end

function Settings:goToLevel(level)
    self:switchPage(function()
        while #self.pages > math.max(1, level) do table.remove(self.pages) end
    end)
    self:redraw()
end

-- The menu KOReader's callbacks expect (TouchMenu's), as far as they use it
function Settings:makeTouchMenu()
    local settings = self
    return {
        show_parent = self,
        updateItems = function() settings:redraw() end,
        closeMenu = function() settings:close() end,
        backToUpperMenu = function() settings:goToLevel(#settings.pages - 1) end,
        onClose = function() settings:close() end,
    }
end

-- Gestures ------------------------------------------------------------------------------

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end

-- The pressed look first, drawn fast, then the action
function Settings:press(set, rect, action)
    set(true)
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        set(false)
        action()
    end)
end

-- A screenful, from the page buttons or the device's page keys
function Settings:scrollPage(direction)
    local area = self:listArea()
    local step = area.h - PageButtons:new(area).h
    self.scroll:scrollTo(self.scroll.offset + direction * step, "partial")
end

-- Leaving a page for another: the drag ended, its place kept, the other's taken up
function Settings:switchPage(change)
    self.scroll:cancel()
    self:page().offset = self.scroll.offset
    change()
    self.scroll.offset = self:page().offset or 0
end

function Settings:onTap(_, ges)
    if self.scroll.dragging then return true end
    local pos = ges.pos
    if hit(self.back_rect, pos) then
        self:press(function(on) self.pressed = on and "back" or nil end, self.back_rect, function() self:close() end)
        return true
    end
    if #self.pages > 1 and self.crumbs then
        for _i, c in ipairs(self.crumbs) do
            if hit(c.rect, pos) then
                self:goToLevel(c.level)
                return true
            end
        end
    end
    local area = self:listArea()
    if not hit(area, pos) then return true end
    if self.page_buttons then
        local which = self.page_buttons:hit(pos)
        if which then
            self:press(function(on) self.pressed_page = on and which or nil end,
                which == "up" and self.page_buttons.up or self.page_buttons.down,
                function() self:scrollPage(which == "up" and -1 or 1) end)
            return true
        end
    end
    for _i, row in ipairs(self:rowRects()) do
        if hit(row.rect, pos) and pos.y >= area.y then
            if not itemEnabled(row.item) then return true end
            self:press(function(on) self.pressed_row = on and row.index or nil end, row.rect,
                function() self:select(row.item, row.rect) end)
            return true
        end
    end
    return true
end

-- A page of radio items, few enough, is a choice of values: the firmware's popup
local function choiceItems(sub)
    local items = visibleItems(sub)
    if #items == 0 or not Choice.fits(#items) then return nil end
    for _i, item in ipairs(items) do
        if not item.radio or hasPage(item) then return nil end
    end
    return items
end

-- As KOReader's TouchMenu runs an item. row: where it is on screen, for a choice's popup.
function Settings:select(item, row)
    if item.tap_input or item.tap_input_func then
        if not item.keep_menu_open then self:close() end
        -- InputContainer's, as TouchMenu uses
        self:onInput(item.tap_input or item.tap_input_func())
        return
    end
    if hasPage(item) then
        local sub = item.sub_item_table_func and item.sub_item_table_func() or item.sub_item_table
        local items = row and sub and choiceItems(sub)
        if items then
            local choices = {}
            for _i, c in ipairs(items) do
                table.insert(choices, { text = itemText(c), checked = itemChecked(c) })
            end
            -- Redraw the row unpressed first: the popup fades what it finds on screen
            UIManager:setDirty(self, function() return "ui", row end)
            Choice:new{
                choices = choices,
                row = row,
                on_choose = function(i) self:select(items[i]) end,
            }:show()
            return
        end
        self:openPage(item)
        return
    end
    local callback = item.callback_func and item.callback_func() or item.callback
    if not callback then
        self:redraw()
        return
    end
    local ok, err = pcall(callback, self.touchmenu)
    if not ok then logger.warn("pbui: menu item failed:", err) end
    if item.checked or item.checked_func then
        if not item.check_callback_closes_menu then self:redraw() end
    elseif not item.keep_menu_open then
        self:close()
    else
        self:redraw()
    end
end

function Settings:onHold(_, ges)
    for _i, row in ipairs(self:rowRects()) do
        if hit(row.rect, ges.pos) and ges.pos.y >= self:listArea().y then
            local item = row.item
            local hold = item.hold_callback_func and item.hold_callback_func() or item.hold_callback
            if hold then
                if item.hold_keep_menu_open == false then self:close() end
                hold(self.touchmenu, item)
            else
                local help = item.help_text_func and item.help_text_func(self.touchmenu) or item.help_text
                if help then UIManager:show(InfoMessage:new{ text = help }) end
            end
            return true
        end
    end
    return true
end

function Settings:onSwipe(_, ges)
    if ges.direction == "east" and #self.pages > 1 and not self.scroll.dragging then
        self:goToLevel(#self.pages - 1)
    else
        self.scroll:onSwipe(ges)
    end
    return true
end

function Settings:onPan(_, ges) self.scroll:onPan(ges) return true end
function Settings:onPanRelease() self.scroll:onPanRelease() return true end
Settings.onHoldPan = Settings.onPan
function Settings:onHoldRelease(_, ges)
    if self.scroll.dragging then self.scroll:onPanRelease() end
    return true
end

function Settings:onNextPage() self:scrollPage(1) return true end
function Settings:onPrevPage() self:scrollPage(-1) return true end

function Settings:onBack()
    if #self.pages > 1 then
        self:goToLevel(#self.pages - 1)
    else
        self:close()
    end
    return true
end

-- KOReader asks its menu to close at times (opening a book, say); this is that menu here
function Settings:onCloseReaderMenu()
    self:close()
end

function Settings:onSetDimensions()
    self:close()
end

return Settings
