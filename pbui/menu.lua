--[[--
The reader's menu, as PocketBook's reader shows it after a tap in the middle of the page:
the status bar and a toolbar at the top, a panel of buttons, a page slider and the page
number at the bottom, all drawn over the page, which doesn't move.

Layout from the firmware's MainMenu.qml, MainMenuTopPanel.qml, MainMenuBottomPanel.qml,
Scroller.qml and Pager.qml, checked against captures from the Era Color.

While the slider is dragged, the buttons give way to the chapter and the page it would
go to, and the page only turns when it's let go.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("gettext")
local Screen = Device.screen

local Icons = require("pbui/icons")
local StatusBar = require("pbui/statusbar")
local Theme = require("pbui/theme")

local dp = Theme.dp

-- The shortest time between redraws of the panel while the slider is dragged (seconds)
local DRAG_INTERVAL = 0.05

local Menu = InputContainer:extend{
    name = "pbui_menu",
    ui = nil,
    -- Called with an action name for buttons that aren't wired up yet
    on_unavailable = nil,
}

-- The bottom panel's buttons. The firmware shows Voice too when the device has audio;
-- KOReader can't use PocketBook's text-to-speech, so it's left out, as the firmware does
-- on devices without audio.
local BUTTONS = {
    { id = "settings", icon = "font_settings", pressed = "font_settings_inv", text = _("Settings") },
    { id = "rotate", icon = "rotate", pressed = "rotate_inv", text = _("Rotate") },
    { id = "note", icon = "note", pressed = "desktop_app_notes_f", text = _("Note") },
    { id = "dictionary", icon = "desktop_app_dictionary", pressed = "desktop_app_dictionary_f", text = _("Dictionary") },
}

function Menu:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    self.covers_fullscreen = false

    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Pan = { GestureRange:new{ ges = "pan", range = self.dimen } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
        -- A drag that starts with a pause comes as a hold, hold_pans and a hold_release
        HoldPan = { GestureRange:new{ ges = "hold_pan", range = self.dimen } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
    }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end

    self.status_bar = StatusBar:new{ width = w }
    self.drawDragLater = function()
        self.drag_scheduled = false
        if self.drag_x then self:drawDrag() end
    end
    self:layout(w, h)
    self:readPages()
end

function Menu:layout(w, h)
    local icon = 110 * Theme.dp_scale / (300 * 1.16 / 160) -- the theme's toolbar icons
    icon = math.floor(icon + 0.5)

    -- Top: the status bar and its line, then the toolbar between two lines
    local header_y = Theme.status_bar_height + Theme.line
    local body_y = header_y + Theme.line
    local body_h = Theme.header_height
    self.top_rect = Geom:new{ x = 0, y = 0, w = w, h = body_y + body_h + Theme.line }
    self.header = { line_y = header_y, body_y = body_y, body_h = body_h, bottom_line_y = body_y + body_h }

    local icon_y = body_y + math.floor((body_h - icon) / 2 + 0.5)
    local back = Geom:new{ x = dp(8), y = icon_y, w = icon, h = icon }
    local contents = Geom:new{ x = back.x + back.w + dp(10), y = icon_y, w = icon, h = icon }
    local bookmark = Geom:new{ x = w - dp(4) - icon, y = icon_y, w = icon, h = icon }
    local search = Geom:new{ x = bookmark.x - dp(10) - icon, y = icon_y, w = icon, h = icon }
    local title = Geom:new{ x = contents.x + contents.w, y = body_y, w = search.x - contents.x - contents.w, h = body_h }
    self.top_buttons = {
        { id = "back", icon = "back", pressed = "back_inv", rect = back },
        { id = "contents", icon = "list_menu", pressed = "list_menu_inv", rect = contents },
        { id = "search", icon = "search", pressed = "search_inv", rect = search },
        { id = "bookmark", icon = "bookmark", pressed = "bookmark_inv", rect = bookmark },
    }
    self.title_rect = title

    -- Bottom, from the screen's edge up: the page number, the slider, the buttons
    local pointer = Icons.widget("fw2_slider_icon")
    self.pointer = pointer
    local pointer_size = pointer and pointer:getSize() or Geom:new{ w = dp(32), h = dp(32) }
    self.pager_rect = Geom:new{ x = dp(22), y = h - Theme.pager_height, w = w - 2 * dp(22), h = Theme.pager_height }
    self.slider_rect = Geom:new{
        x = dp(30), y = self.pager_rect.y - pointer_size.h,
        w = w - 2 * dp(30), h = pointer_size.h,
    }
    self.pointer_size = pointer_size
    local row_h = dp(126)
    local row_y = self.slider_rect.y - row_h
    self.bottom_line_y = row_y - Theme.line
    self.bottom_rect = Geom:new{ x = 0, y = self.bottom_line_y, w = w, h = h - self.bottom_line_y }
    self.row_rect = Geom:new{ x = dp(33), y = row_y, w = w - 2 * dp(33), h = row_h }

    local button_w = math.floor(self.row_rect.w / #BUTTONS)
    local button_icon_y = row_y + dp(21.2)
    self.bottom_buttons = {}
    for i, b in ipairs(BUTTONS) do
        local cell = Geom:new{ x = self.row_rect.x + (i - 1) * button_w, y = row_y, w = button_w, h = row_h }
        table.insert(self.bottom_buttons, {
            id = b.id, icon = b.icon, pressed = b.pressed, text = b.text, cell = cell,
            rect = Geom:new{ x = cell.x + math.floor((button_w - icon) / 2), y = button_icon_y, w = icon, h = icon },
        })
    end
end

-- Page numbers ---------------------------------------------------------------------------

function Menu:readPages()
    self.page = self.ui:getCurrentPage()
    self.page_count = self.ui.document:getPageCount()
    self.bookmarked = self.ui.bookmark and self.ui.bookmark:isPageBookmarked() or false
end

-- The track runs between the pointer's centres at either end
function Menu:trackEnds()
    local half = math.floor(self.pointer_size.w / 2)
    return self.slider_rect.x + half, self.slider_rect.x + self.slider_rect.w - half
end

function Menu:pageAt(x)
    local x0, x1 = self:trackEnds()
    local f = math.max(0, math.min(1, (x - x0) / (x1 - x0)))
    if self.page_count <= 1 then return 1 end
    return math.floor(1 + f * (self.page_count - 1) + 0.5)
end

function Menu:xOfPage(page)
    local x0, x1 = self:trackEnds()
    if self.page_count <= 1 then return x0 end
    return math.floor(x0 + (page - 1) / (self.page_count - 1) * (x1 - x0) + 0.5)
end

-- Painting ------------------------------------------------------------------------------

local function paintIcon(bb, name, rect)
    local icon = Icons.widget(name)
    if not icon then return end
    local size = icon:getSize()
    icon:paintTo(bb, rect.x + math.floor((rect.w - size.w) / 2), rect.y + math.floor((rect.h - size.h) / 2))
end

local function paintText(bb, text, face, rect, align)
    local tw = TextWidget:new{ text = text, face = face, max_width = rect.w }
    local size = tw:getSize()
    local x = rect.x
    if align ~= "left" then x = rect.x + math.floor((rect.w - size.w) / 2) end
    tw:paintTo(bb, x, rect.y + math.floor((rect.h - size.h) / 2))
    tw:free()
    return size
end

function Menu:paintTop(bb)
    local w = self.dimen.w
    self.status_bar:paintTo(bb, 0, 0)
    local hd = self.header
    bb:paintRect(0, hd.line_y, w, Theme.line, Theme.BLACK)
    bb:paintRect(0, hd.body_y, w, hd.body_h, Theme.WHITE)
    bb:paintRect(0, hd.bottom_line_y, w, Theme.line, Theme.BLACK)
    for _, b in ipairs(self.top_buttons) do
        local name = b.icon
        if b.id == "bookmark" and self.bookmarked then name = "bookmark_on" end
        if self.pressed == b.id then name = b.id == "bookmark" and self.bookmarked and "bookmark_on_inv" or b.pressed end
        paintIcon(bb, name, b.rect)
    end
    local title = self.ui.doc_props and self.ui.doc_props.display_title or ""
    -- The firmware shows the file name; KOReader's title is the file's name without
    -- metadata, or the book's title with it
    if self.ui.document and self.ui.document.file then
        title = self.ui.document.file:match("([^/]+)$") or title
    end
    paintText(bb, title, Theme.face("body"), self.title_rect)
end

function Menu:paintSlider(bb)
    local r = self.slider_rect
    local cy = r.y + math.floor((r.h - 1) / 2)
    local x0, x1 = self:trackEnds()
    local dot = dp(4)
    local thin = 1
    local thick = 2 * thin + (thin % 2)
    -- The end dots, the thin track and the thick part up to the pointer
    bb:paintCircle(x0 + math.floor(dot / 2), cy, math.floor(dot / 2), Theme.BLACK)
    bb:paintCircle(x1 - math.floor(dot / 2), cy, math.floor(dot / 2), Theme.BLACK)
    bb:paintRect(x0 + dp(2), cy - math.floor(thin / 2), x1 - x0 - 2 * dp(2), thin, Theme.BLACK)
    -- While dragged, the bar follows the finger exactly, not the page's position
    local px = self.drag_x or self:xOfPage(self.page)
    if px > x0 then
        bb:paintRect(x0 + dp(2), cy - math.floor(thick / 2), px - x0 - dp(2), thick, Theme.BLACK)
    end
    -- The pointer hides while it's dragged
    if not self.drag_page and self.pointer then
        local s = self.pointer_size
        self.pointer:paintTo(bb, px - math.floor(s.w / 2), r.y)
    end
end

function Menu:paintBottom(bb)
    local w, h = self.dimen.w, self.dimen.h
    bb:paintRect(0, self.bottom_line_y, w, Theme.line, Theme.BLACK)
    bb:paintRect(0, self.bottom_line_y + Theme.line, w, h - self.bottom_line_y - Theme.line, Theme.WHITE)

    if self.drag_page then
        -- The chapter and the page it would go to, in place of the buttons
        local row = self.row_rect
        local page_face = Theme.face_points(10)
        local page_text = TextWidget:new{ text = string.format("%d / %d", self.drag_page, self.page_count), face = page_face }
        local ps = page_text:getSize()
        local py = row.y + math.floor((row.h - ps.h) / 2)
        page_text:paintTo(bb, row.x + math.floor((row.w - ps.w) / 2), py)
        page_text:free()
        local chapter = self.ui.toc and self.ui.toc:getTocTitleByPage(self.drag_page) or ""
        if chapter ~= "" then
            local ct = TextWidget:new{ text = chapter, face = Theme.face_points(9), max_width = row.w }
            local cs = ct:getSize()
            ct:paintTo(bb, row.x + math.floor((row.w - cs.w) / 2), py - dp(10) - cs.h)
            ct:free()
        end
    else
        for _, b in ipairs(self.bottom_buttons) do
            paintIcon(bb, self.pressed == b.id and b.pressed or b.icon, b.rect)
            local label = Geom:new{ x = b.cell.x, y = b.rect.y + b.rect.h + dp(8), w = b.cell.w, h = Theme.line_height("body") }
            paintText(bb, b.text, Theme.face("body"), label)
        end
    end

    self:paintSlider(bb)

    if not self.drag_page then
        -- The firmware anchors the number by its bottom, which puts it a little lower
        -- than centring a line of text does
        local r = self.pager_rect
        paintText(bb, string.format("%d / %d", self.page, self.page_count), Theme.face("body_small"),
            Geom:new{ x = r.x, y = r.y + dp(2.3), w = r.w, h = r.h })
    end
end

function Menu:paintTo(bb, x, y)
    -- While the slider is dragged only the bottom panel changes; the top is already on
    -- screen, and nothing beneath has been redrawn
    if not self.bottom_only then self:paintTop(bb) end
    self.bottom_only = nil
    self:paintBottom(bb)
end

-- Showing and closing -------------------------------------------------------------------

function Menu:show()
    UIManager:show(self)
    UIManager:setDirty(nil, "ui", self.top_rect)
    UIManager:setDirty(nil, "ui", self.bottom_rect)
end

function Menu:onClose()
    self:cancelDrag()
    UIManager:close(self)
    UIManager:setDirty(nil, "ui", self.top_rect)
    UIManager:setDirty(nil, "ui", self.bottom_rect)
    return true
end

function Menu:refresh(rect, mode)
    UIManager:setDirty(self, function() return mode or "ui", rect end)
end

-- Gestures ------------------------------------------------------------------------------

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end

-- The slider is easier to hit than the pointer: its whole row
function Menu:inSlider(pos)
    local r = self.slider_rect
    return pos.y >= r.y - dp(10) and pos.y < r.y + r.h + dp(10)
end

-- A button's pressed look first, drawn fast, then its action, as the firmware does
function Menu:press(id, rect, action)
    self.pressed = id
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        self.pressed = nil
        action()
    end)
end

function Menu:onTap(_, ges)
    local pos = ges.pos
    if hit(self.status_bar:getHandleArea(), pos) then
        self:press(nil, self.top_rect, function() self:act("panel") end)
        return true
    end
    for _, b in ipairs(self.top_buttons) do
        if hit(b.rect, pos) then
            self:press(b.id, b.rect, function() self:act(b.id) end)
            return true
        end
    end
    if hit(self.title_rect, pos) then
        self:act("title")
        return true
    end
    if hit(self.top_rect, pos) then return true end

    for _, b in ipairs(self.bottom_buttons) do
        if hit(b.cell, pos) then
            self:press(b.id, b.rect, function() self:act(b.id) end)
            return true
        end
    end
    if self:inSlider(pos) then
        self:goToPage(self:pageAt(pos.x))
        return true
    end
    if hit(self.pager_rect, pos) then
        self:act("go_to")
        return true
    end
    if hit(self.bottom_rect, pos) then return true end

    -- Anywhere on the page closes the menu
    return self:onClose()
end

function Menu:onPan(_, ges)
    if not self.drag_page and not self:inSlider(ges.pos) then return true end
    local x0, x1 = self:trackEnds()
    local x = math.max(x0, math.min(x1, math.floor(ges.pos.x + 0.5)))
    if x == self.drag_x then return true end
    local first = self.drag_page == nil
    self.drag_x = x
    self.drag_page = self:pageAt(x)
    -- Pans come faster than the screen can show them. Each one only moves the bar; the
    -- panel is redrawn at most every DRAG_INTERVAL, at the latest position, so a backlog
    -- of pans never plays out after the finger has stopped.
    if first then
        self:drawDrag("ui")
    elseif not self.drag_scheduled then
        self.drag_scheduled = true
        UIManager:scheduleIn(DRAG_INTERVAL, self.drawDragLater)
    end
    return true
end

-- The panel changes in black and white while it's dragged, as the firmware's does
function Menu:drawDrag(mode)
    self.bottom_only = true
    self:refresh(self.bottom_rect, mode or "a2")
end

function Menu:endDrag(x)
    self:cancelDrag()
    self:goToPage(self:pageAt(x))
end

function Menu:cancelDrag()
    if self.drag_scheduled then
        UIManager:unschedule(self.drawDragLater)
        self.drag_scheduled = false
    end
    self.drag_page, self.drag_x, self.bottom_only = nil, nil, nil
end

function Menu:onPanRelease(_, ges)
    if self.drag_page then self:endDrag(ges.pos.x) end
    return true
end

-- A quick drag ends as a swipe (sometimes after some pans), whose pos is where it started;
-- the page is where it was let go
function Menu:onSwipe(_, ges)
    if self.drag_page or self:inSlider(ges.pos) then
        self:endDrag((ges.end_pos or ges.pos).x)
    end
    return true
end

function Menu:onHold()
    return true
end

Menu.onHoldPan = Menu.onPan

function Menu:onHoldRelease(_, ges)
    if self.drag_page then self:endDrag(ges.pos.x) end
    return true
end

function Menu:goToPage(page)
    if page ~= self.page then
        if self.ui.link then self.ui.link:addCurrentLocationToStack() end
        self.ui:handleEvent(Event:new("GotoPage", page))
    end
    self:readPages()
    self:refresh(self.bottom_rect)
end

-- Actions -------------------------------------------------------------------------------

local EVENTS = {
    -- Leaves KOReader for the device's own library, as the firmware's reader does
    back = "Exit",
    contents = "ShowToc",
    search = "ShowFulltextSearchInput",
    title = "ShowBookInfo",
    go_to = "ShowGotoDialog",
    -- Until the plugin has its own: KOReader's bottom menu and main menu
    settings = "ShowConfigMenu",
    panel = "ShowMenu",
}

function Menu:act(id)
    if id == "bookmark" then
        self:onClose()
        self.ui:handleEvent(Event:new("ToggleBookmark"))
        return
    end
    if id == "rotate" then
        self:onClose()
        self.ui:handleEvent(Event:new("IterateRotation"))
        return
    end
    local event = EVENTS[id]
    if event then
        self:onClose()
        self.ui:handleEvent(Event:new(event))
        return
    end
    logger.info("pbui: not available yet:", id)
    if self.on_unavailable then self.on_unavailable(id) end
    self:refresh(self.bottom_rect)
end

return Menu
