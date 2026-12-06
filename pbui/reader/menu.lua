--[[--
The reader's menu, as PocketBook's reader shows it after a tap in the middle of the page:
the status bar and a toolbar at the top, a panel of buttons, a page slider and the page
number at the bottom, all drawn over the page, which doesn't move.

Layout from the firmware's MainMenu.qml, MainMenuTopPanel.qml, MainMenuBottomPanel.qml,
Scroller.qml and Pager.qml, checked against the firmware's captures.

While the slider is dragged, the buttons give way to the chapter and the page it would
go to, and the page only turns when it's let go.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local logger = require("logger")
local Screen = Device.screen

local A2 = require("pbui/device/a2")
local Book = require("pbui/base/book")
local Draw = require("pbui/base/draw")
local Overlay = require("pbui/base/overlay")
local Slider = require("pbui/widgets/slider")
local StatusBar = require("pbui/reader/statusbar")
local Theme = require("pbui/base/theme")
local Throttle = require("pbui/base/throttle")

local dp = Theme.dp

-- The shortest time between redraws of the panel while the slider is dragged (seconds)

local Menu = Overlay:extend {
    name = "pbui_menu",
    ui = nil,
    -- Called with an action name for buttons that aren't wired up yet
    on_unavailable = nil,
    -- Opens the Settings ("settings") or Rotate ("rotate") sheet
    open_sheet = nil,
    -- Opens the Contents screen
    open_contents = nil,
    -- Enters Note mode
    open_note_mode = nil,
    -- Opens the system panel, given a function closing the menu
    open_panel = nil,
}

-- The bottom panel's buttons. The firmware shows Voice too when the device has audio;
-- KOReader can't use PocketBook's text-to-speech, so it's left out, as the firmware does
-- on devices without audio.
local BUTTONS = {
    {
        id = "settings",
        icon = "font_settings",
        pressed = "font_settings_inv",
        text = _("Settings"),
    },
    { id = "rotate", icon = "rotate", pressed = "rotate_inv", text = _("Rotate") },
    { id = "note", icon = "note", pressed = "desktop_app_notes_f", text = _("Note") },
    {
        id = "dictionary",
        icon = "desktop_app_dictionary",
        pressed = "desktop_app_dictionary_f",
        text = _("Dictionary"),
    },
}

function Menu:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }

    self:keys { Close = "Back" }

    self.status_bar = StatusBar:new { width = w, owner = self }
    self.drag_throttle = Throttle.new(function()
        if self.drag_x then self:drawDrag() end
    end)
    self:layout(w, h)
    -- A drag that starts with a pause comes as a hold, hold_pans and a hold_release
    self:listen { "tap", "pan", "pan_release", "swipe", "hold", "hold_pan", "hold_release" }
    self:readPages()
end

function Menu:layout(w, h)
    local icon = Theme.icon_size

    -- Top: the status bar and its line, then the toolbar between two lines
    local header_y = Theme.status_bar_height + Theme.line
    local body_y = header_y + Theme.line
    local body_h = Theme.header_height
    self.top_rect = Geom:new { x = 0, y = 0, w = w, h = body_y + body_h + Theme.line }
    self.header =
        { line_y = header_y, body_y = body_y, body_h = body_h, bottom_line_y = body_y + body_h }

    local icon_y = body_y + math.floor((body_h - icon) / 2 + 0.5)
    -- The back chevron where the book menu's is (Contents, the firmware's AppHeader), so it
    -- doesn't jump between them as the firmware's does (dp(8) in here, MainMenuTopPanel.qml)
    local back = Theme.headerIconRect(dp(10), Theme.status_bar_height + Theme.line)
    local contents = Geom:new { x = dp(8) + icon + dp(10), y = icon_y, w = icon, h = icon }
    local bookmark = Geom:new { x = w - dp(4) - icon, y = icon_y, w = icon, h = icon }
    local search = Geom:new { x = bookmark.x - dp(10) - icon, y = icon_y, w = icon, h = icon }
    local title = Geom:new {
        x = contents.x + contents.w,
        y = body_y,
        w = search.x - contents.x - contents.w,
        h = body_h,
    }
    self.top_buttons = {
        { id = "back", icon = "back", pressed = "back_inv", rect = back },
        { id = "contents", icon = "list_menu", pressed = "list_menu_inv", rect = contents },
        { id = "search", icon = "search", pressed = "search_inv", rect = search },
        { id = "bookmark", icon = "bookmark", pressed = "bookmark_inv", rect = bookmark },
    }
    self.title_rect = title

    -- Bottom, from the screen's edge up: the page number, the slider, the buttons
    self.pager_rect = Geom:new {
        x = dp(22),
        y = h - Theme.pager_height,
        w = w - 2 * dp(22),
        h = Theme.pager_height,
    }
    self.slider =
        Slider:new { pointer = "fw2_slider_icon", dot = dp(4), thin = 1, rect = Geom:new {} }
    local pointer_h = self.slider.pointer_size.h
    self.slider_rect = Geom:new {
        x = dp(30),
        y = self.pager_rect.y - pointer_h,
        w = w - 2 * dp(30),
        h = pointer_h,
    }
    self.slider.rect = self.slider_rect
    local row_h = dp(126)
    local row_y = self.slider_rect.y - row_h
    self.bottom_line_y = row_y - Theme.line
    self.bottom_rect = Geom:new { x = 0, y = self.bottom_line_y, w = w, h = h - self.bottom_line_y }
    self.row_rect = Geom:new { x = dp(33), y = row_y, w = w - 2 * dp(33), h = row_h }

    local button_w = math.floor(self.row_rect.w / #BUTTONS)
    local button_icon_y = row_y + dp(21.2)
    self.bottom_buttons = {}
    for i, button in ipairs(BUTTONS) do
        local cell = Geom:new {
            x = self.row_rect.x + (i - 1) * button_w,
            y = row_y,
            w = button_w,
            h = row_h,
        }
        table.insert(self.bottom_buttons, {
            id = button.id,
            icon = button.icon,
            pressed = button.pressed,
            text = button.text,
            cell = cell,
            rect = Geom:new {
                x = cell.x + math.floor((button_w - icon) / 2),
                y = button_icon_y,
                w = icon,
                h = icon,
            },
        })
    end
    self:layoutTargets()
end

-- What a tap or touch takes, in the order they're tried: the status bar's handle, the
-- toolbar's buttons and title, the panel's buttons (not while the slider is dragged, when
-- they give way to the page it would go to)
function Menu:layoutTargets()
    local function act(id)
        return function()
            self:runAction(id)
        end
    end
    self.targets = {
        -- Its press shows nothing, only redraws the toolbar, so not on touch
        {
            rect = self.top_rect,
            hit = self.status_bar:getHandleArea(),
            action = act("panel"),
            tap_only = true,
        },
    }
    for _i, b in ipairs(self.top_buttons) do
        table.insert(self.targets, { id = b.id, rect = b.rect, action = act(b.id) })
    end
    table.insert(self.targets, { id = "title", rect = self.title_rect, action = act("title") })
    for _i, button in ipairs(self.bottom_buttons) do
        table.insert(self.targets, {
            id = button.id,
            rect = button.rect,
            hit = button.cell,
            action = act(button.id),
            enabled = function()
                return not self.drag_page
            end,
        })
    end
end

-- Page numbers ---------------------------------------------------------------------------

function Menu:readPages()
    self.page = self.ui:getCurrentPage()
    self.page_count = self.ui.document:getPageCount()
    self.bookmarked = self.ui.bookmark and self.ui.bookmark:isPageBookmarked() or false
end

function Menu:pageAt(x)
    if self.page_count <= 1 then return 1 end
    return math.floor(1 + self.slider:fractionAt(x) * (self.page_count - 1) + 0.5)
end

function Menu:pageFraction(page)
    if self.page_count <= 1 then return 0 end
    return (page - 1) / (self.page_count - 1)
end

function Menu:paintTop(bb)
    local w = self.dimen.w
    self.status_bar:paintTo(bb, 0, 0)
    local header = self.header
    Draw.fill(bb, 0, header.line_y, w, Theme.line, Theme.BLACK)
    Draw.fill(bb, 0, header.body_y, w, header.body_h, Theme.WHITE)
    Draw.fill(bb, 0, header.bottom_line_y, w, Theme.line, Theme.BLACK)
    for _index, button in ipairs(self.top_buttons) do
        local name = button.icon
        if button.id == "bookmark" and self.bookmarked then name = "bookmark_on" end
        if self.pressed == button.id then
            name = button.id == "bookmark" and self.bookmarked and "bookmark_on_inv"
                or button.pressed
        end
        Draw.icon(bb, name, button.rect)
    end
    local title = Book.title(self.ui)
    local tr = self.title_rect
    Draw.text(bb, title, Theme.face("body"), tr)
    -- Pressed, the firmware's TextButton: white on black across the toolbar's height
    if self.pressed == "title" then Draw.invertRegion(bb, tr.x, tr.y, tr.w, tr.h) end
end

-- While it's dragged the bar follows the finger exactly, not the page's position, and
-- the pointer hides
function Menu:paintSlider(bb)
    self.slider:paintTo(bb, self:pageFraction(self.page), self.drag_x, self.drag_page ~= nil)
end

function Menu:paintBottom(bb)
    local w, h = self.dimen.w, self.dimen.h
    Draw.fill(bb, 0, self.bottom_line_y, w, Theme.line, Theme.BLACK)
    Draw.fill(
        bb,
        0,
        self.bottom_line_y + Theme.line,
        w,
        h - self.bottom_line_y - Theme.line,
        Theme.WHITE
    )

    if self.drag_page then
        -- The chapter and the page it would go to, in place of the buttons
        local row = self.row_rect
        local text_size = Draw.text(
            bb,
            string.format("%d / %d", self.drag_page, self.page_count),
            Theme.facePoints(10),
            row
        )
        local page_y = row.y + math.floor((row.h - text_size.h) / 2)
        local chapter = self.ui.toc and self.ui.toc:getTocTitleByPage(self.drag_page) or ""
        if chapter ~= "" then
            -- Above the page, dp(10) apart
            local face = Theme.facePoints(9)
            local line_h = Theme.faceLineHeight(face)
            Draw.text(
                bb,
                chapter,
                face,
                Geom:new { x = row.x, y = page_y - dp(10) - line_h, w = row.w, h = line_h }
            )
        end
    else
        for _index, button in ipairs(self.bottom_buttons) do
            Draw.icon(bb, self.pressed == button.id and button.pressed or button.icon, button.rect)
            local label = Geom:new {
                x = button.cell.x,
                y = button.rect.y + button.rect.h + dp(8),
                w = button.cell.w,
                h = Theme.lineHeight("body"),
            }
            Draw.text(bb, button.text, Theme.face("body"), label)
        end
    end

    self:paintSlider(bb)

    if not self.drag_page then
        -- The firmware anchors the number by its bottom, which puts it a little lower
        -- than centring a line of text does
        local pager_rect = self.pager_rect
        Draw.text(
            bb,
            string.format("%d / %d", self.page, self.page_count),
            Theme.face("body_small"),
            Geom:new {
                x = pager_rect.x,
                y = pager_rect.y + dp(2.3),
                w = pager_rect.w,
                h = pager_rect.h,
            }
        )
    end
end

function Menu:paintTo(bb, x, y)
    -- While the slider is dragged only the bottom panel changes; the top is already on
    -- screen, and nothing beneath has been redrawn
    if not self.bottom_only then self:paintTop(bb) end
    self.bottom_only = nil
    self:paintBottom(bb)
end

function Menu:show()
    UIManager:show(self)
    UIManager:setDirty(nil, "ui", self.top_rect)
    UIManager:setDirty(nil, "ui", self.bottom_rect)
end

function Menu:onClose()
    self:cancelDrag()
    UIManager:close(self)
    -- One refresh over both panels, so they go together: KOReader only merges refreshes
    -- that overlap, and the panels' don't, so two would go to the screen one after the other
    UIManager:setDirty(nil, "ui", self.top_rect:combine(self.bottom_rect))
    return true
end

function Menu:refresh(rect, mode)
    UIManager:setDirty(self, function()
        return mode or "ui", rect
    end)
end

-- The slider is easier to hit than the pointer: its whole row
function Menu:inSlider(pos)
    local r = self.slider_rect
    return pos.y >= r.y - dp(10) and pos.y < r.y + r.h + dp(10)
end

-- What's left after the targets
function Menu:onTapElse(pos)
    if pos:intersectWith(self.top_rect) then return true end
    if self:inSlider(pos) then
        self:goToPage(self:pageAt(pos.x))
        return true
    end
    if pos:intersectWith(self.pager_rect) then
        self:runAction("go_to")
        return true
    end
    if pos:intersectWith(self.bottom_rect) then return true end

    -- Anywhere on the page closes the menu
    return self:onClose()
end

function Menu:onPan(_args, ges)
    if not self.drag_page and not self:inSlider(ges.pos) then return true end
    local x = self.slider:clampX(ges.pos.x)
    if x == self.drag_x then return true end
    local first = self.drag_page == nil
    self.drag_x = x
    self.drag_page = self:pageAt(x)
    -- Pans come faster than the screen can show them. Each one only moves the bar; the
    -- panel is redrawn at most every Throttle.INTERVAL, at the latest position.
    if first then
        A2.begin()
        self:drawDrag("ui")
    else
        self.drag_throttle:poke()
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
    self.drag_throttle:cancel()
    self.drag_page, self.drag_x, self.bottom_only = nil, nil, nil
    A2.finish()
end

function Menu:onPanRelease(_args, ges)
    if self.drag_page then self:endDrag(ges.pos.x) end
    return true
end

-- A quick drag ends as a swipe (sometimes after some pans), whose pos is where it started;
-- the page is where it was let go
function Menu:onSwipe(_args, ges)
    if self.drag_page or self:inSlider(ges.pos) then self:endDrag((ges.end_pos or ges.pos).x) end
    return true
end

function Menu:onHold()
    return true
end

Menu.onHoldPan = Menu.onPan

function Menu:onHoldRelease(_args, ges)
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

local EVENTS = {
    bookmark = "ToggleBookmark",
    -- Leaves KOReader for the device's own library, as the firmware's reader does
    back = "Exit",
    search = "ShowFulltextSearchInput",
    go_to = "ShowGotoDialog",
}

-- What the menu's own buttons open, through the callbacks it's given: { callback, its
-- argument }
local OPENS = {
    dictionary = { "open_dictionary_mode" },
    note = { "open_note_mode" },
    contents = { "open_contents" },
    -- The book's title: the plugin's Book info, as the firmware's
    title = { "open_contents", "info" },
    settings = { "open_sheet", "settings" },
    rotate = { "open_sheet", "rotate" },
}

function Menu:runAction(id)
    -- The panel opens over the menu, which it closes if its action goes elsewhere
    if id == "panel" and self.open_panel then
        self.open_panel(function()
            self:onClose()
        end)
        return
    end
    local open = OPENS[id]
    if open and self[open[1]] then
        self:onClose()
        self[open[1]](open[2])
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
