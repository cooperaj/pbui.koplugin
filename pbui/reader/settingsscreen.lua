--[[--
KOReader's settings, laid out as the firmware's Settings app: the status bar, a "SETTINGS"
header, a breadcrumb bar on pages below the first, and rows with an icon, a label and, on
the right, "..." for a page of its own, a switch, or the current value.

The first page has a row for each of KOReader's main menu tabs; the pages under them are
that menu's items, so every one of KOReader's settings is here. The firmware's header has a
home button and no way back to the book; this one has a back chevron that returns to it. The
status bar's handle opens the system panel, as everywhere (main.lua's showPanel).

The Settings app isn't Qt, so its layout was measured from the firmware's captures.

pbui's own settings (menuitems.lua) carry their help as `pbui_help`: their rows are taller,
the help in smaller, dark grey type under the name and the switch beside the name, so a
tap only flips the switch.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local InfoMessage = require("ui/widget/infomessage")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local logger = require("logger")
local Screen = Device.screen

local Choice = require("pbui/widgets/choice")
local DragScroll = require("pbui/widgets/dragscroll")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Overlay = require("pbui/base/overlay")
local PageButtons = require("pbui/widgets/pagebuttons")
local StatusBar = require("pbui/reader/statusbar")
local Theme = require("pbui/base/theme")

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

local SettingsScreen = Overlay:extend {
    name = "pbui_settings",
    ui = nil,
    -- Opens the system panel, given a function closing the settings; without it, no handle
    open_panel = nil,
}

function SettingsScreen:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }
    self.covers_fullscreen = true
    self:keys { Back = "Back", NextPage = "PgFwd", PrevPage = "PgBack" }
    -- The panel's handle, as the firmware's Settings shows it: the system panel (open_panel),
    -- whose own gear is the way to the device's Settings
    self.status_bar =
        StatusBar:new { width = w, show_handle = self.open_panel ~= nil, owner = self }
    self.pages = { self:rootPage() }
    -- What KOReader's menu callbacks are given as their menu, to refresh or close it
    self.touchmenu = self:makeTouchMenu()
    self:layout()
    -- The list follows the finger (see dragscroll.lua); each page keeps its own place
    self.scroll = DragScroll:new {
        area = function()
            return self:listArea()
        end,
        height = function()
            return self:contentHeight()
        end,
        redraw = function(mode)
            self:page().offset = self.scroll.offset
            self:redraw(self:listArea(), mode)
        end,
    }
    self:layoutTargets()
    self:listen { "tap", "hold", "swipe", "pan", "pan_release", "hold_pan", "hold_release" }
end

-- What a tap takes, in the order they're tried: the status bar's handle, the back chevron,
-- the crumbs, the page buttons. None is live while a drag scrolls the list. The crumbs and
-- the page buttons are where the last paint put them, so this is laid out again after each
-- (paintTo). The rows come after them, in onTapElse.
function SettingsScreen:layoutTargets()
    local function idle()
        return not self.scroll.dragging
    end
    local targets = {}
    if self.open_panel then
        table.insert(targets, {
            rect = self.status_bar:getHandleArea(),
            plain = true,
            enabled = idle,
            action = function()
                self.open_panel(function()
                    self:close()
                end)
            end,
        })
    end
    table.insert(targets, {
        id = "back",
        rect = self.back_rect,
        enabled = idle,
        action = function()
            self:close()
        end,
    })
    for _i, crumb in ipairs(self.crumbs or {}) do
        table.insert(targets, {
            rect = crumb.rect,
            plain = true,
            enabled = function()
                return idle() and #self.pages > 1
            end,
            action = function()
                self:goToLevel(crumb.level)
            end,
        })
    end
    local page_buttons = self.page_buttons
    if page_buttons then
        for _i, which in ipairs { "up", "down" } do
            table.insert(targets, {
                id = which,
                rect = page_buttons[which],
                field = "pressed_page",
                enabled = idle,
                action = function()
                    self:scrollPage(which == "up" and -1 or 1)
                end,
            })
        end
    end
    self.targets = targets
end

function SettingsScreen:rootPage()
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
    return { title = _("Settings"), items = items, offset = 0 }
end

function SettingsScreen:layout()
    local w = self.dimen.w
    local header_y = Theme.status_bar_height + Theme.line
    -- The Settings app's header is the shared controls' height, a pixel less than the reader's
    self.header = Geom:new { x = 0, y = header_y, w = w, h = Theme.status_bar_height_panel }
    self.back_rect = Theme.headerIconRect(fd(18), header_y)
    self.header_line_y = header_y + self.header.h
    self.crumb_h = dp(46) -- with its line; a pixel's gap follows it
    self.row_h = fd(103)
end

function SettingsScreen:page()
    return self.pages[#self.pages]
end

function SettingsScreen:listArea()
    local top = self.header_line_y + 1
    if #self.pages > 1 then top = top + self.crumb_h + 1 end
    return Geom:new { x = 0, y = top, w = self.dimen.w, h = self.dimen.h - top }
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

-- KOReader's menus hide items it marks as hidden for this device or state
local function visibleItems(items)
    local list = {}
    for _i, item in ipairs(items) do
        local hidden = item.hidden_func and item.hidden_func() or item.hidden
        if not hidden and (item.text or item.text_func) then table.insert(list, item) end
    end
    return list
end

-- The page's items as shown, and whether any has an icon: worked out at each paint (a
-- setting's callback can hide or show others), and read in between, as at every move
-- of a drag
function SettingsScreen:updateVisible()
    local page = self:page()
    page.visible = visibleItems(page.items)
    page.has_icons = false
    for _i, item in ipairs(page.visible) do
        if item.pbui_icon then page.has_icons = true end
    end
    -- Each row's top in the list, and the list's height after the last
    page.tops = {}
    local y = 0
    for i, item in ipairs(page.visible) do
        page.tops[i] = y
        y = y + self:rowHeight(item, page.has_icons)
    end
    page.rows_h = y
    return page.visible
end

function SettingsScreen:visibleCount()
    return #(self:page().visible or self:updateVisible())
end

-- A row's text starts here, after the icons' column when the page has one
function SettingsScreen:textX(has_icons)
    return has_icons and fd(152) or fd(76)
end

-- The space a row keeps on the right, past its switch, "..." or value
local RIGHT_MARGIN = fd(70)
-- The space between the switch and the text beside it
local SWITCH_GAP = dp(20)

-- Padding above a help row's name and below its help, and between the two
local HELP_PAD_TOP, HELP_GAP, HELP_PAD_BOTTOM = dp(16), dp(6), dp(11)
-- The help's ink: dark grey, set apart from the name, still easy to read on e-ink
local HELP_COLOR = Blitbuffer.COLOR_GRAY_5

-- The help under a row's name, kept clear of the column the switch is in, so the text
-- doesn't run on under it; kept while the screen is open
function SettingsScreen:helpBox(item, has_icons)
    self.help_boxes = self.help_boxes or {}
    local box = self.help_boxes[item]
    if not box then
        local x = self:textX(has_icons)
        local switch_widget = Icons.widget("switch_on")
        local switch_w = switch_widget and switch_widget:getSize().w or dp(70)
        local width = self.dimen.w - RIGHT_MARGIN - switch_w - SWITCH_GAP - x
        box = TextBoxWidget:new {
            text = item.pbui_help,
            face = Theme.face("body_small"),
            width = width,
            fgcolor = HELP_COLOR,
        }
        self.help_boxes[item] = box
    end
    return box
end

function SettingsScreen:rowHeight(item, has_icons)
    if not item.pbui_help then return self.row_h end
    local h = HELP_PAD_TOP
        + Theme.faceLineHeight(Theme.face("body"))
        + HELP_GAP
        + self:helpBox(item, has_icons):getSize().h
        + HELP_PAD_BOTTOM
        + 1
    return math.max(self.row_h, h)
end

-- The rows, and when they don't fit, room after them for the page buttons, so the last row
-- can scroll clear of them
function SettingsScreen:contentHeight()
    self:visibleCount()
    local rows = self:page().rows_h
    if rows > self:listArea().h then rows = rows + PageButtons.height() end
    return rows
end

function SettingsScreen:paintHeader(bb)
    local w = self.dimen.w
    self.status_bar:paintTo(bb, 0, 0)
    Draw.fill(bb, 0, self.header.y, w, self.header.h, Theme.WHITE)
    Draw.icon(bb, self.pressed == "back" and "back_inv" or "back", self.back_rect)
    Draw.text(bb, _("Settings"):upper(), Theme.face("body"), self.header)
    Draw.fill(bb, 0, self.header_line_y, w, Theme.line, Theme.BLACK)
end

-- "··· › Page › Page ›": the first crumb goes back to the top, the others to their page.
-- When they don't all fit, the nearest ones show.
function SettingsScreen:paintCrumbs(bb)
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
    Draw.icon(bb, "pbui_crumb_root", Geom:new { x = 0, y = y, w = root_w, h = h })
    table.insert(self.crumbs, { level = 1, rect = Geom:new { x = 0, y = y, w = root_w, h = h } })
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
        local title_w = math.min(Draw.textWidth(title, face), w - x - pad_l - pad_r - divider_w)
        local rect = Geom:new { x = x + pad_l, y = y, w = title_w, h = h }
        Draw.text(bb, title, face, rect, "left")
        table.insert(
            self.crumbs,
            { level = i, rect = Geom:new { x = x, y = y, w = title_w + pad_l + pad_r, h = h } }
        )
        x = x + pad_l + title_w + pad_r
        addDivider()
    end
end

function SettingsScreen:rowRects()
    local area = self:listArea()
    local page = self:page()
    local rows = {}
    local off = self.scroll.offset
    for i, item in ipairs(page.visible) do
        local y = area.y + page.tops[i] - off
        if y >= area.y + area.h then break end
        local h = (page.tops[i + 1] or page.rows_h) - page.tops[i]
        if y + h > area.y then
            table.insert(
                rows,
                { item = item, index = i, rect = Geom:new { x = 0, y = y, w = area.w, h = h } }
            )
        end
    end
    return rows
end

function SettingsScreen:paintRow(bb, row, has_icons)
    local item, row_rect = row.item, row.rect
    local w = row_rect.w
    local body_h = row_rect.h - 1
    local enabled = itemEnabled(item)
    local color = enabled and Theme.BLACK or Theme.GREY
    local icon = Theme.icon_size
    if item.pbui_icon then
        Draw.icon(bb, item.pbui_icon, Geom:new { x = fd(51), y = row_rect.y, w = icon, h = body_h })
    end
    local text_x = self:textX(has_icons)
    local right = w - RIGHT_MARGIN

    -- On the right: the page's "...", a switch or the value
    local right_w = 0
    if hasPage(item) then
        right_w = Draw.text(
            bb,
            "…",
            Theme.face("body"),
            Geom:new { x = right - dp(40), y = row_rect.y, w = dp(40) + dp(1.8), h = body_h },
            "right",
            color
        ).w
    elseif (item.checked_func or item.checked ~= nil) and not item.radio then
        local name = itemChecked(item) and (enabled and "switch_on" or "switch_on_disabled")
            or "switch_off"
        local switch_widget = Icons.widget(name)
        if switch_widget then
            local switch_size = switch_widget:getSize()
            -- Beside the name, on a row with help under it
            local sw_y = item.pbui_help
                    and row_rect.y + HELP_PAD_TOP + math.floor(
                        (Theme.faceLineHeight(Theme.face("body")) - switch_size.h) / 2
                    )
                or row_rect.y + math.floor((body_h - switch_size.h) / 2)
            switch_widget:paintTo(bb, right - switch_size.w, sw_y)
            right_w = switch_size.w
        end
    elseif item.radio then
        local name = itemChecked(item) and "radiobtn_checked" or "radiobtn"
        Draw.icon(bb, name, Geom:new { x = right - icon, y = row_rect.y, w = icon, h = body_h })
        right_w = icon
    end
    local value = item.mandatory_func and item.mandatory_func() or item.mandatory
    if value ~= nil then value = tostring(value) end
    if value and right_w == 0 then
        right_w = Draw.text(
            bb,
            value,
            Theme.face("body_small"),
            Geom:new { x = text_x, y = row_rect.y, w = right - text_x, h = body_h },
            "right",
            color
        ).w
    end

    local gap = right_w > 0 and dp(10) or 0
    local text_w = right - right_w - gap - text_x
    if item.pbui_help then
        -- The name on top, its help under it
        local line_h = Theme.faceLineHeight(Theme.face("body"))
        local name_y = row_rect.y + HELP_PAD_TOP
        Draw.text(
            bb,
            itemText(item),
            Theme.face("body"),
            Geom:new { x = text_x, y = name_y, w = text_w, h = line_h },
            "left",
            color
        )
        local box = self:helpBox(item, has_icons)
        box:paintTo(bb, text_x, name_y + line_h + HELP_GAP)
    else
        Draw.text(
            bb,
            itemText(item),
            Theme.face("body"),
            Geom:new { x = text_x, y = row_rect.y, w = text_w, h = body_h },
            "left",
            color
        )
    end

    local side = dp(25.3)
    Draw.dottedLine(bb, side, row_rect.y + body_h, w - 2 * side, Theme.BLACK)

    if self.pressed_row == row.index then
        -- Only while pressed, redrawn a moment later (draw.lua, "Two device pitfalls", 2)
        bb:invertRect(0, row_rect.y, w, body_h)
    end
end

function SettingsScreen:paintList(bb)
    local area = self:listArea()
    Draw.fill(bb, area.x, area.y, area.w, area.h, Theme.WHITE)
    local page = self:page()
    for _i, row in ipairs(self:rowRects()) do
        self:paintRow(bb, row, page.has_icons)
    end
    -- Page buttons and the scroll bar, when the rows don't all fit. The bar stops above
    -- the buttons.
    self.page_buttons = nil
    if self:contentHeight() > area.h then
        self.page_buttons = PageButtons:new(area)
        self.page_buttons:paintTo(bb, self.pressed_page)
        local bar_area =
            Geom:new { x = area.x, y = area.y, w = area.w, h = area.h - self.page_buttons.h }
        self.scroll:paintBar(bb, bar_area)
    end
end

function SettingsScreen:paintTo(bb, x, y)
    self:updateVisible()
    -- The list first: rows scrolled up past its top go under the header
    self:paintList(bb)
    self:paintHeader(bb)
    if #self.pages > 1 then self:paintCrumbs(bb) end
    self:layoutTargets()
end

function SettingsScreen:show()
    UIManager:show(self, "ui")
end

--- Back to the book.
function SettingsScreen:close()
    self.scroll:cancel()
    for _item, box in pairs(self.help_boxes or {}) do
        box:free()
    end
    self.help_boxes = nil
    UIManager:close(self, "ui")
end

function SettingsScreen:openPage(item)
    local sub = item.sub_item_table_func and item.sub_item_table_func() or item.sub_item_table
    if not sub or #sub == 0 then return end
    self:switchPage(function()
        table.insert(self.pages, { title = itemText(item), items = sub, offset = 0 })
    end)
    self:redraw()
end

function SettingsScreen:goToLevel(level)
    self:switchPage(function()
        while #self.pages > math.max(1, level) do
            table.remove(self.pages)
        end
    end)
    self:redraw()
end

-- The menu KOReader's callbacks expect (TouchMenu's), as far as they use it
function SettingsScreen:makeTouchMenu()
    local settings = self
    return {
        show_parent = self,
        updateItems = function()
            settings:redraw()
        end,
        closeMenu = function()
            settings:close()
        end,
        backToUpperMenu = function()
            settings:goToLevel(#settings.pages - 1)
        end,
        onClose = function()
            settings:close()
        end,
    }
end

-- A screenful, from the page buttons or the device's page keys
function SettingsScreen:scrollPage(direction)
    local area = self:listArea()
    local step = area.h - PageButtons.height()
    self.scroll:scrollTo(self.scroll.offset + direction * step, "partial")
end

-- Leaving a page for another: the drag ended, its place kept, the other's taken up
function SettingsScreen:switchPage(change)
    self.scroll:cancel()
    self:page().offset = self.scroll.offset
    change()
    self.scroll.offset = self:page().offset or 0
end

-- What's left after the targets: the rows (pressed on the tap, not on touch). Every tap is taken
function SettingsScreen:onTapElse(pos)
    if self.scroll.dragging then return true end
    local area = self:listArea()
    if not pos:intersectWith(area) then return true end
    for _i, row in ipairs(self:rowRects()) do
        if pos:intersectWith(row.rect) and pos.y >= area.y then
            if not itemEnabled(row.item) then return true end
            self:pressWith(
                function(on)
                    self.pressed_row = on and row.index or nil
                end,
                row.rect,
                function()
                    self:select(row.item, row.rect)
                end
            )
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
function SettingsScreen:select(item, row)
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
            UIManager:setDirty(self, function()
                return "ui", row
            end)
            Choice:new({
                choices = choices,
                row = row,
                on_choose = function(i)
                    self:select(items[i])
                end,
            }):show()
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

function SettingsScreen:onHold(_args, ges)
    for _i, row in ipairs(self:rowRects()) do
        if ges.pos:intersectWith(row.rect) and ges.pos.y >= self:listArea().y then
            local item = row.item
            local hold = item.hold_callback_func and item.hold_callback_func() or item.hold_callback
            if hold then
                if item.hold_keep_menu_open == false then self:close() end
                hold(self.touchmenu, item)
            else
                local help = item.help_text_func and item.help_text_func(self.touchmenu)
                    or item.help_text
                if help then UIManager:show(InfoMessage:new { text = help }) end
            end
            return true
        end
    end
    return true
end

function SettingsScreen:onSwipe(_args, ges)
    if ges.direction == "east" and #self.pages > 1 and not self.scroll.dragging then
        self:goToLevel(#self.pages - 1)
    else
        self.scroll:onSwipe(ges)
    end
    return true
end

function SettingsScreen:onPan(_args, ges)
    self.scroll:onPan(ges)
    return true
end
function SettingsScreen:onPanRelease()
    self.scroll:onPanRelease()
    return true
end
SettingsScreen.onHoldPan = SettingsScreen.onPan
function SettingsScreen:onHoldRelease(_args, ges)
    if self.scroll.dragging then self.scroll:onPanRelease() end
    return true
end

function SettingsScreen:onNextPage()
    self:scrollPage(1)
    return true
end
function SettingsScreen:onPrevPage()
    self:scrollPage(-1)
    return true
end

function SettingsScreen:onBack()
    if #self.pages > 1 then
        self:goToLevel(#self.pages - 1)
    else
        self:close()
    end
    return true
end

-- KOReader asks its menu to close at times (opening a book, say); this is that menu here
function SettingsScreen:onCloseReaderMenu()
    self:close()
end

function SettingsScreen:onSetDimensions()
    self:close()
end

return SettingsScreen
