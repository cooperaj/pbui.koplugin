--[[--
The reader's Contents screen, as the firmware's: full screen, the system status bar, a
header with back and "<TAB> / <BOOK TITLE>" in capitals (the file's name when the book
has no title), then four icon tabs (contents,
bookmarks, notes, book info) with a line under the chosen one, and the chosen tab's list.

Layout from the firmware's ContentRoot2.qml, TabButton.qml, tabs/BaseTab.qml, ContentTab.qml
and BookmarksTab.qml, and the shared controls' AppHeader.qml and GlobalValues.qml:

- Header: dp(55.46) high, back dp(10) in; a long title starts after it, cut short with "…".
- Tabs: the width shared four ways, as high as the header; the chosen one's line,
  dp(2.13) high, rounded on top, along its bottom a pixel up; a line under them all.
- Rows: dp(54) and a dotted line, inset dp(18) each side. Contents rows indent dp(24) a
  level; the current chapter is white on black. A pressed row shows a frame inside it.
- Lists scroll with the finger (dragscroll.lua), with page buttons and a scroll bar when
  they don't fit, and room after the last row for the buttons.

The notes tab is notes.lua, book info bookinfo.lua.

The notes' text size (its header's A+): the firmware's NotesFontSizeSettingsPanel, the
shared controls' TallScrollerSubmitPanel (`stock-notes-textsize`). It lies over the header
and the tabs, the list staying where it was: × at the left and ✓ at the right, dp(10) in as
back is, FONT SIZE between them; under the header's line, − and + dp(16) in with the
shared controls' slider between them (GradationScroller: five steps, a tick at each step
between its ends). The list follows the slider as it moves; ✓ keeps the size, × puts the
kept one back.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen

local Book = require("pbui/book")
local BookInfo = require("pbui/bookinfo")
local Notes = require("pbui/notes")
local DragScroll = require("pbui/dragscroll")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local PageButtons = require("pbui/pagebuttons")
local Slider = require("pbui/slider")
local StatusBar = require("pbui/statusbar")
local Theme = require("pbui/theme")

local dp = Theme.dp

local SIDE = 18     -- separatorSideOffset
local ROW = 54      -- defaultListItemHeight, before its line
local INDENT = 24   -- a contents level
-- The pressed frame: the shared controls' defaultBorderThickness, 6 px on the Era Color
local function frameThickness() return math.max(2, math.floor(6 * Theme.dp_scale / 2.175 + 0.5)) end

local function hit(rect, pos)
    return pos.x >= rect.x and pos.x < rect.x + rect.w and pos.y >= rect.y and pos.y < rect.y + rect.h
end

-- A list in a tab ----------------------------------------------------------------------

local List = {}
List.__index = List

--- rows(): the rows, each { ... }; paintRow(bb, row, rect, pressed_part); select(row, part);
--- part(row, pos, rect): which part of a row a tap is on ("row" if not given);
--- empty: { header, text } shown when there are none; first(): the row to start at;
--- button(): the text of a button along the bottom, between the page buttons, or nil;
--- press_button(): its action.
function List:new(o)
    o = setmetatable(o, self)
    return o
end

function List:layout(body)
    self.body = body
    self.row_h = dp(ROW) + Theme.line
    self.rows_cache = self.rows()
    if not self.scroll then
        self.scroll = DragScroll:new{
            area = function() return self.body end,
            -- Room after the last row for the page buttons, as the firmware's lists have
            height = function() return #self.rows_cache * self.row_h + Theme.fromDesign(105) end,
            redraw = function(mode) self.screen:redraw(self.body, mode) end,
        }
        local first = self.first and self.first() or 1
        -- The firmware's scrollToCurrentItem: the row at the top, as far as it goes
        self.scroll.offset = (first - 1) * self.row_h
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
end

function List:fits()
    return #self.rows_cache * self.row_h <= self.body.h
end

function List:rowRect(i)
    local b = self.body
    return Geom:new{ x = 0, y = b.y + (i - 1) * self.row_h - self.scroll.offset, w = b.w, h = self.row_h }
end

function List:paintTo(bb)
    local b = self.body
    Draw.fill(bb, b.x, b.y, b.w, b.h, Theme.WHITE)
    if #self.rows_cache == 0 and self.empty then
        self:paintEmpty(bb)
        return
    end
    for i, row in ipairs(self.rows_cache) do
        local r = self:rowRect(i)
        if r.y + r.h > b.y and r.y < b.y + b.h then
            self.paintRow(bb, row, r, self.pressed == i and self.pressed_part or nil)
            -- The dotted line, clipped to the screen (Draw.dottedLine)
            Draw.dottedLine(bb, dp(SIDE), r.y + r.h - Theme.line, r.w - 2 * dp(SIDE), Theme.BLACK)
        end
    end
    self.page_buttons = nil
    if not self:fits() then
        self.page_buttons = PageButtons:new(b)
        self.page_buttons:paintTo(bb, self.pressed_page)
        local bar = Geom:new{ x = b.x, y = b.y, w = b.w, h = b.h - self.page_buttons.h - dp(2.16) }
        self.scroll:paintBar(bb, bar)
    end
    self:paintButton(bb)
end

-- The button between the page buttons (RoundedCornerTextButton): as high as them, a
-- dp(27) gap each side, its top corners rounded, running off the bottom; its text in
-- capitals. White on black while pressed.
function List:buttonRect()
    local text = self.button and self.button()
    if not text then return nil end
    local b = self.body
    local h = Theme.fromDesign(105)
    local w = b.w - 2 * dp(82) - 2 * dp(27)
    return Geom:new{ x = b.x + math.floor((b.w - w) / 2), y = b.y + b.h - h, w = w, h = h }, text
end

function List:paintButton(bb)
    local rect, text = self:buttonRect()
    if not rect then return end
    local pressed = self.pressed_button
    Draw.topRoundedBox(bb, rect, dp(5.4), Theme.BLACK, pressed and Theme.BLACK or Theme.WHITE)
    Draw.text(bb, text:upper(), Theme.face("body"), rect, nil, pressed and Theme.WHITE or Theme.BLACK)
end

--- The rows again (after one opens or closes), the list where it was.
function List:refresh()
    self.rows_cache = self.rows()
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
    self.screen:redraw(self.body)
end

function List:paintEmpty(bb)
    local b = self.body
    local side = Theme.fromDesign(140)
    local w = b.w - 2 * side
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local y = b.y + math.floor(b.h / 2) - dp(40)
    for i, part in ipairs({ { self.empty.header, true }, { self.empty.text, false } }) do
        if part[1] and part[1] ~= "" then
            local tb = TextBoxWidget:new{
                text = part[1], face = Theme.face("body", part[2]), width = w, alignment = "center",
            }
            tb:paintTo(bb, b.x + side, y)
            y = y + tb:getSize().h + (i == 1 and dp(10) or 0)
            tb:free()
        end
    end
end

function List:onTap(pos)
    if self.scroll.dragging or not hit(self.body, pos) then return end
    if self.page_buttons then
        local which = self.page_buttons:hit(pos)
        if which then
            local rect = which == "up" and self.page_buttons.up or self.page_buttons.down
            self.screen:press(rect, function(on) self.pressed_page = on and which or nil end, function()
                local step = self.body.h - self.page_buttons.h
                self.scroll:scrollTo(self.scroll.offset + (which == "up" and -1 or 1) * step, "partial")
            end)
            return
        end
    end
    local button = self:buttonRect()
    if button and hit(button, pos) then
        self.screen:press(button, function(on) self.pressed_button = on end, function() self.press_button() end)
        return
    end
    for i, row in ipairs(self.rows_cache) do
        local r = self:rowRect(i)
        if hit(r, pos) then
            local part = self.part and self.part(row, pos, r) or "row"
            self.screen:press(r, function(on) self.pressed = on and i or nil; self.pressed_part = on and part or nil end,
                function() self.select(row, part) end)
            return
        end
    end
end

function List:onPan(ges) self.scroll:onPan(ges) end
function List:onPanRelease() self.scroll:onPanRelease() end
function List:onSwipe(ges) return self.scroll:onSwipe(ges) end
function List:cancel() if self.scroll then self.scroll:cancel() end end

-- The screen ----------------------------------------------------------------------------

local Contents = InputContainer:extend{
    name = "pbui_contents",
    ui = nil,
    -- Called with an action name for what isn't wired up yet
    on_unavailable = nil,
    -- The tab to open on: "contents", "bookmarks", "notes" or "info"
    tab = "contents",
    -- Opens the system panel, from the status bar's handle
    open_panel = nil,
}

function Contents:init()
    self.covers_fullscreen = true
    self.status_bar = StatusBar:new{ width = Screen:getWidth() }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.tabs = {
        { id = "contents", icon = "list_menu", title = _("Contents"), list = self:contentsList() },
        { id = "bookmarks", icon = "audio_book_bookmark_white", title = _("Bookmarks"), list = self:bookmarksList() },
        { id = "notes", icon = "note", title = _("Notes"), list = Notes:new{ ui = self.ui } },
        { id = "info", icon = "info", title = _("Book info"), list = BookInfo:new{ ui = self.ui } },
    }
    for i, t in ipairs(self.tabs) do
        if t.id == self.tab then self.current = i end
        if t.list then t.list.screen = self end
    end
    self.current = self.current or 1
    local shown = self.tabs[self.current].list
    if shown and shown.onShown then shown:onShown() end
    self:layout()
end

function Contents:layout()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    local range = self.dimen
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = range } },
        Hold = { GestureRange:new{ ges = "hold", range = range } },
        Pan = { GestureRange:new{ ges = "pan", range = range } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = range } },
        Swipe = { GestureRange:new{ ges = "swipe", range = range } },
        HoldPan = { GestureRange:new{ ges = "hold_pan", range = range } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = range } },
    }
    if self.status_bar.width ~= w then self.status_bar = StatusBar:new{ width = w } end
    local icon = Theme.icon_size
    local header_y = Theme.status_bar_height + Theme.line
    self.header = Geom:new{ x = 0, y = header_y, w = w, h = Theme.status_bar_height_panel }
    self.back_rect = Geom:new{ x = dp(10), y = header_y + math.floor((self.header.h - icon) / 2), w = icon, h = icon }
    self.header_line_y = header_y + self.header.h - Theme.line
    -- The tabs, as high as the header, sharing the width
    local tabs_y = self.header_line_y + Theme.line
    local tabs_h = math.max(icon, Theme.status_bar_height_panel)
    local x = 0
    for i, t in ipairs(self.tabs) do
        local tw = math.floor(w * i / #self.tabs) - x
        t.rect = Geom:new{ x = x, y = tabs_y, w = tw, h = tabs_h }
        x = x + tw
    end
    self.tabs_line_y = tabs_y + tabs_h - Theme.line
    self.body = Geom:new{ x = 0, y = self.tabs_line_y + Theme.line, w = w, h = h - self.tabs_line_y - Theme.line }
    local list = self.tabs[self.current].list
    if list then list:layout(self.body) end
    -- A tab showing a picture (Book info's cover) asks for dithered refreshes, as KOReader's
    -- ImageWidget does. On colour PocketBooks that hint is what has KOReader run InkView's
    -- adjustAreaDefault() over the screen before refreshing it: the saturation and
    -- brightness boost the firmware gives covers, without which they look washed out.
    self.dithered = (list and list.hasPicture and list:hasPicture()) or nil
    if self.size_panel then self:layoutSizePanel() end
end

-- The notes' text size panel -------------------------------------------------------------

local function panelIconRect(name, x, cy)
    local icon = Icons.widget(name)
    local size = icon and icon:getSize() or Geom:new{ w = Theme.icon_size, h = Theme.icon_size }
    return Geom:new{ x = x, y = cy - math.floor(size.h / 2), w = size.w, h = size.h }
end

function Contents:layoutSizePanel()
    local p = self.size_panel
    local w, hd = self.dimen.w, self.header
    local cy = hd.y + math.floor((hd.h - Theme.line) / 2)
    p.close_rect = panelIconRect("close", dp(10), cy)
    local done = panelIconRect("done", 0, cy)
    done.x = w - dp(10) - done.w
    p.done_rect = done
    -- The slider's row, where the tabs are
    local row_y = self.header_line_y + Theme.line
    p.row = Geom:new{ x = 0, y = row_y, w = w, h = self.tabs_line_y - row_y }
    local rcy = row_y + math.floor(p.row.h / 2)
    p.minus_rect = panelIconRect("minus", dp(16), rcy)
    local plus = panelIconRect("plus", 0, rcy)
    plus.x = w - dp(16) - plus.w
    p.plus_rect = plus
    local slider = Slider:new{
        pointer = "fw2_slider_icon", dot = Theme.fromDesign(10), thin = math.floor(dp(1.6) + 0.5),
        steps = #Notes.TEXT_SIZES - 1, rect = Geom:new{},
    }
    local ph = slider.pointer_size.h
    local sx = p.minus_rect.x + p.minus_rect.w
    slider.rect = Geom:new{ x = sx, y = rcy - math.floor(ph / 2), w = plus.x - sx, h = ph }
    p.slider = slider
end

--- Opens the panel for a list with textSize() and setTextSize(step, keep) (the notes').
function Contents:openSizePanel(list)
    self.size_panel = { list = list }
    self:layoutSizePanel()
    self:redraw(self:sizePanelArea())
end

function Contents:sizePanelArea()
    local hd = self.header
    return Geom:new{ x = 0, y = hd.y, w = self.dimen.w, h = self.body.y - hd.y }
end

--- Closes the panel: keep, the size shown is kept; else the kept one comes back.
function Contents:closeSizePanel(keep)
    local p = self.size_panel
    if not p then return end
    self.size_panel = nil
    if keep then
        p.list:setTextSize(p.list:textSize(), true)
    else
        p.list:setTextSize(nil)
    end
    self:redraw(self:sizePanelArea())
end

-- The step under a point on the slider, 1 to the number of sizes
function Contents:sizeStepAt(x)
    local p = self.size_panel
    local steps = p.slider.steps
    return math.floor(p.slider:fractionAt(x) * steps + 0.5) + 1
end

function Contents:trySize(step)
    local p = self.size_panel
    step = math.max(1, math.min(#Notes.TEXT_SIZES, step))
    if step == p.list:textSize() then return end
    p.list:setTextSize(step)
    self:redraw(p.row)
end

function Contents:paintSizePanel(bb)
    local p = self.size_panel
    local w, hd = self.dimen.w, self.header
    Draw.fill(bb, 0, hd.y, w, self.body.y - hd.y, Theme.WHITE)
    for _, b in ipairs({ { "close", p.close_rect }, { "done", p.done_rect } }) do
        if p.pressed == b[1] then
            Draw.iconInvertedCircle(bb, b[1], b[2])
        else
            Draw.icon(bb, b[1], b[2])
        end
    end
    Draw.text(bb, _("Font size"):upper(), Theme.face("body"), Geom:new{ x = 0, y = hd.y, w = w, h = hd.h - Theme.line })
    Draw.fill(bb, 0, self.header_line_y, w, Theme.line, Theme.BLACK)
    Draw.icon(bb, p.pressed == "minus" and "minus_inv" or "minus", p.minus_rect)
    Draw.icon(bb, p.pressed == "plus" and "plus_inv" or "plus", p.plus_rect)
    p.slider:paintTo(bb, (p.list:textSize() - 1) / p.slider.steps)
    Draw.fill(bb, 0, self.tabs_line_y, w, Theme.line, Theme.BLACK)
end

-- A tap while the panel's open, anywhere over it. Returns true if it took it.
function Contents:sizePanelTap(pos)
    local p = self.size_panel
    local function press(name, rect, action)
        self:press(rect, function(on) p.pressed = on and name or nil end, action)
    end
    if hit(p.close_rect, pos) then
        press("close", p.close_rect, function() self:closeSizePanel(false) end)
    elseif hit(p.done_rect, pos) then
        press("done", p.done_rect, function() self:closeSizePanel(true) end)
    elseif hit(p.minus_rect, pos) then
        press("minus", p.minus_rect, function() self:trySize(p.list:textSize() - 1) self:redraw(p.minus_rect) end)
    elseif hit(p.plus_rect, pos) then
        press("plus", p.plus_rect, function() self:trySize(p.list:textSize() + 1) self:redraw(p.plus_rect) end)
    elseif hit(p.row, pos) then
        self:trySize(self:sizeStepAt(pos.x))
    elseif not hit(self:sizePanelArea(), pos) then
        return false
    end
    return true
end

-- The tab's own buttons at the header's right (the notes' filter, sort and text size:
-- NotesTab.qml's headerRow, pixelsFromDesign(20) from the edge, 12 apart). Asked of the tab
-- each time: their look follows its state
function Contents:headerButtons()
    local list = self.tabs[self.current].list
    if not (list and list.headerButtons) then return {} end
    local icon = Theme.icon_size
    local hd = self.header
    local buttons = list:headerButtons()
    local bx = self.dimen.w - Theme.fromDesign(20)
    for i = #buttons, 1, -1 do
        bx = bx - icon
        buttons[i].rect = Geom:new{ x = bx, y = hd.y + math.floor((hd.h - icon) / 2), w = icon, h = icon }
        bx = bx - Theme.fromDesign(12)
    end
    return buttons
end

-- Painting ------------------------------------------------------------------------------

function Contents:paintTo(bb, x, y)
    local w = self.dimen.w
    local list = self.tabs[self.current].list
    if list then list:paintTo(bb) end

    -- Over the list's rows scrolled up past its top: the status bar, header and tabs
    self.status_bar:paintTo(bb, 0, 0)
    local hd = self.header
    Draw.fill(bb, 0, hd.y, w, self.body.y - hd.y, Theme.WHITE)
    Draw.icon(bb, self.pressed_back and "back_inv" or "back", self.back_rect)
    local title = (self.tabs[self.current].title .. " / " .. Book.title(self.ui)):upper()
    local face = Theme.face("body")
    local left = self.back_rect.x + self.back_rect.w
    local right = w - left
    local header_buttons = self:headerButtons()
    if header_buttons[1] then right = header_buttons[1].rect.x - Theme.fromDesign(12) end
    local tw = Draw.textWidth(title, face)
    local cx = math.floor(w / 2)
    if tw <= 2 * math.min(cx - left, right - cx) then
        Draw.text(bb, title, face, Geom:new{ x = 0, y = hd.y, w = w, h = hd.h - Theme.line })
    else
        Draw.text(bb, title, face, Geom:new{ x = left, y = hd.y, w = right - left, h = hd.h - Theme.line }, "left")
    end
    -- The tab's buttons: inverted in a black circle while their popup is open
    for _, b in ipairs(header_buttons) do
        local r = b.rect
        if b.inverted or self.pressed_header == b.id then
            Draw.iconInvertedCircle(bb, b.icon, r)
        else
            Draw.icon(bb, b.icon, r)
        end
        if b.badge then
            -- A colour's spot at the icon's top left (the firmware's small_circle)
            bb:paintCircle(r.x + dp(14), r.y + dp(14), dp(7), b.badge)
        end
    end
    Draw.fill(bb, 0, self.header_line_y, w, Theme.line, Theme.BLACK)

    for i, t in ipairs(self.tabs) do
        Draw.icon(bb, t.icon, t.rect)
        if i == self.current then
            -- dp(2.13) of a line twice as thick with rounded ends: rounded on top only
            local lh = dp(4 * 0.53333)
            local inner = dp(8 * 0.53333)
            local ly = t.rect.y + t.rect.h - 1 - lh
            bb:paintRoundedRect(t.rect.x, ly, t.rect.w, inner, Theme.BLACK, math.floor(inner / 2))
            Draw.fill(bb, t.rect.x, ly + lh, t.rect.w, inner - lh + 1, Theme.WHITE)
        end
    end
    Draw.fill(bb, 0, self.tabs_line_y, w, Theme.line, Theme.BLACK)
    if self.size_panel then self:paintSizePanel(bb) end
end

-- Showing and closing -------------------------------------------------------------------

function Contents:show()
    UIManager:show(self, "ui")
end

function Contents:redraw(rect, mode)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.dimen end)
end

function Contents:onClose()
    if self.size_panel then
        self.size_panel.list:setTextSize(nil)
        self.size_panel = nil
    end
    for _, t in ipairs(self.tabs) do
        if t.list then
            t.list:cancel()
            if t.list.free then t.list:free() end
        end
    end
    UIManager:close(self, "ui")
    return true
end

function Contents:onSetDimensions()
    for _, t in ipairs(self.tabs) do
        if t.list then t.list:cancel() end
    end
    self:layout()
    self:redraw(self.dimen, "full")
end

-- The pressed look first, drawn fast, then the action, as the firmware does
function Contents:press(rect, set, action)
    set(true)
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        set(false)
        action()
    end)
end

-- Leaves for a place in the book
function Contents:goTo(page, xpointer)
    self:onClose()
    if self.ui.link then self.ui.link:addCurrentLocationToStack() end
    if xpointer and self.ui.rolling then
        self.ui:handleEvent(Event:new("GotoXPointer", xpointer, xpointer))
    else
        self.ui:handleEvent(Event:new("GotoPage", page))
    end
end

-- Gestures ------------------------------------------------------------------------------

function Contents:choose(i)
    if i == self.current then return end
    local list = self.tabs[self.current].list
    if list then list:cancel() end
    self.current = i
    local shown = self.tabs[i].list
    if shown and shown.onShown then shown:onShown() end
    self:layout()
    self:redraw()
end

function Contents:onTap(_, ges)
    local pos = ges.pos
    if hit(self.status_bar:getHandleArea(), pos) then
        if self.open_panel then self.open_panel(function() self:onClose() end) end
        return true
    end
    if self.size_panel and self:sizePanelTap(pos) then return true end
    if hit(self.back_rect, pos) then
        self:press(self.back_rect, function(on) self.pressed_back = on end, function() self:onClose() end)
        return true
    end
    for i, t in ipairs(self.tabs) do
        if hit(t.rect, pos) then
            self:choose(i)
            return true
        end
    end
    for _, b in ipairs(self:headerButtons()) do
        if hit(b.rect, pos) then
            local list0 = self.tabs[self.current].list
            if b.id == "font" and list0 and list0.setTextSize then
                self:openSizePanel(list0)
            elseif list0 and list0.onHeaderButton then
                list0:onHeaderButton(b.id, b.rect)
            end
            return true
        end
    end
    local list = self.tabs[self.current].list
    if list then list:onTap(pos) end
    return true
end

local function forward(method)
    return function(self, _, ges)
        local list = self.tabs[self.current].list
        if list then list[method](list, ges) end
        return true
    end
end
local forwardPan, forwardRelease = forward("onPan"), forward("onPanRelease")

-- A drag that starts on the size panel's slider moves it, a step at a time
function Contents:onPan(arg, ges)
    local p = self.size_panel
    if p and (p.dragging or hit(p.row, ges.pos)) then
        p.dragging = true
        self:trySize(self:sizeStepAt(ges.pos.x))
        return true
    end
    return forwardPan(self, arg, ges)
end

function Contents:onPanRelease(arg, ges)
    local p = self.size_panel
    if p and p.dragging then
        p.dragging = nil
        return true
    end
    return forwardRelease(self, arg, ges)
end
Contents.onHoldPan = Contents.onPan
Contents.onHoldRelease = Contents.onPanRelease

function Contents:onSwipe(_, ges)
    local list = self.tabs[self.current].list
    if list and list:onSwipe(ges) then return true end
    return true
end

-- A long press: the tab's, if it has one for it (the notes' row menu)
function Contents:onHold(_, ges)
    local list = self.tabs[self.current].list
    if list and list.onHold then list:onHold(ges.pos) end
    return true
end

-- The tabs' lists -----------------------------------------------------------------------

-- Text in a row: white on the current chapter's black
local function rowText(bb, text, rect, align, current)
    Draw.text(bb, text, Theme.face("body"), rect, align, current and Theme.WHITE or Theme.BLACK)
end

-- Chapters with sections under them open and close with the ＋/− before them (the theme's
-- plus and minus; their "_inv" while pressed; on the current chapter's black, inverted). They start closed, but for
-- those the current chapter is in, as in the firmware; the button along the bottom opens
-- them all, or once they're all open, closes them.
function Contents:contentsList()
    local ui = self.ui
    local entries, current, expanded
    local list

    -- The chapters once, each knowing whether it has sections and which is its parent
    local function load()
        entries = {}
        local toc = ui.toc
        if not toc then return end
        toc:fillToc()
        local parents = {}
        for i, item in ipairs(toc.toc or {}) do
            local depth = item.depth or 1
            local e = { index = i, title = item.title, page = item.page, xpointer = item.xpointer, depth = depth }
            parents[depth] = e
            e.parent = depth > 1 and parents[depth - 1] or nil
            if e.parent then e.parent.has_children = true end
            entries[i] = e
        end
        current = #entries > 0 and toc:getTocIndexByPage(ui:getCurrentPage()) or nil
        expanded = {}
        local e = current and entries[current] and entries[current].parent
        while e do
            expanded[e] = true
            e = e.parent
        end
    end

    local function visible(e)
        local p = e.parent
        while p do
            if not expanded[p] then return false end
            p = p.parent
        end
        return true
    end

    local function anyClosed()
        for _, e in ipairs(entries) do
            if e.has_children and not expanded[e] then return true end
        end
        return false
    end

    local function iconRect(row, r)
        local icon = Theme.icon_size
        return Geom:new{ x = dp(SIDE) + dp(10) + (row.depth - 1) * dp(INDENT), y = r.y, w = icon, h = r.h - Theme.line }
    end

    list = List:new{
        rows = function()
            if not entries then load() end
            local rows = {}
            for _, e in ipairs(entries) do
                if visible(e) then table.insert(rows, e) end
            end
            return rows
        end,
        first = function()
            for i, row in ipairs(list.rows_cache) do
                if row.index == current then return i end
            end
            return 1
        end,
        empty = { header = _("This book doesn't have chapters") },
        part = function(row, pos, r)
            local icon = iconRect(row, r)
            if row.has_children and pos.x < icon.x + icon.w then return "icon" end
            return "row"
        end,
        paintRow = function(bb, row, r, pressed)
            local side = dp(SIDE)
            local is_current = current ~= nil and row.index == current
            if is_current then
                Draw.fill(bb, side, r.y, r.w - 2 * side, r.h, Theme.BLACK)
            end
            local body_h = r.h - Theme.line
            if row.has_children then
                local name = (expanded[row] and "minus" or "plus") .. (pressed == "icon" and "_inv" or "")
                if is_current then
                    Draw.iconInverted(bb, name, iconRect(row, r))
                else
                    Draw.icon(bb, name, iconRect(row, r))
                end
            end
            local text_x = side + side + dp(10) + dp(50) + (row.depth - 1) * dp(INDENT) + dp(8)
            local page_right = r.w - side - side - dp(24)
            local page = tostring(row.page or "")
            if ui.pagemap and ui.pagemap:wantsPageLabels() and row.xpointer then
                page = ui.pagemap:getXPointerPageLabel(row.xpointer, true) or page
            end
            local pw = Draw.textWidth(page, Theme.face("body"))
            rowText(bb, page, Geom:new{ x = page_right - pw, y = r.y, w = pw, h = body_h }, "right", is_current)
            local title_w = page_right - pw - dp(8) - text_x
            rowText(bb, row.title or "", Geom:new{ x = text_x, y = r.y, w = title_w, h = body_h }, "left", is_current)
            if pressed == "row" then
                local t = frameThickness()
                bb:paintBorder(side, r.y, r.w - 2 * side, body_h, t, is_current and Theme.WHITE or Theme.BLACK)
            end
        end,
        select = function(row, part)
            if part == "icon" then
                expanded[row] = not expanded[row] or nil
                list:refresh()
            else
                self:goTo(row.page, row.xpointer)
            end
        end,
        button = function()
            if not entries then return nil end
            local nested = false
            for _, e in ipairs(entries) do
                if e.has_children then nested = true break end
            end
            if not nested then return nil end
            return anyClosed() and _("Expand all") or _("Collapse all")
        end,
        press_button = function()
            local open = anyClosed()
            for _, e in ipairs(entries) do
                if e.has_children then expanded[e] = open or nil end
            end
            list:refresh()
        end,
    }
    return list
end

function Contents:bookmarksList()
    local ui = self.ui
    return List:new{
        rows = function()
            local rows = {}
            local annotation = ui.annotation
            if not annotation or not ui.bookmark then return rows end
            for _, item in ipairs(annotation.annotations or {}) do
                if ui.bookmark.getBookmarkType(item) == "bookmark" then
                    local pageno = item.pageno
                        or (ui.rolling and ui.document:getPageFromXPointer(item.page) or item.page)
                    table.insert(rows, { item = item, pageno = pageno, label = ui.bookmark:getBookmarkPageString(item.page) })
                end
            end
            table.sort(rows, function(a, b) return (a.pageno or 0) < (b.pageno or 0) end)
            return rows
        end,
        empty = {
            header = _("There are no bookmarks yet."),
            text = _("Please, tap on the top right corner of the page to create a bookmark."),
        },
        paintRow = function(bb, row, r, pressed)
            local side = dp(SIDE)
            local icon = Theme.icon_size
            local body_h = r.h - Theme.line
            local icon_rect = Geom:new{ x = side + dp(10), y = r.y, w = icon, h = body_h }
            Draw.icon(bb, "bookmark_on", icon_rect)
            local page = tostring(row.label or row.pageno or "")
            local page_right = r.w - side - dp(24)
            local pw = Draw.textWidth(page, Theme.face("body"))
            rowText(bb, page, Geom:new{ x = page_right - pw, y = r.y, w = pw, h = body_h }, "right")
            local tx = icon_rect.x + icon + dp(8)
            rowText(bb, _("Bookmark"), Geom:new{ x = tx, y = r.y, w = page_right - pw - dp(8) - tx, h = body_h }, "left")
            if pressed then
                bb:paintBorder(side, r.y, r.w - 2 * side, body_h, frameThickness(), Theme.BLACK)
            end
        end,
        select = function(row)
            if ui.bookmark.gotoBookmark then
                self:onClose()
                if ui.link then ui.link:addCurrentLocationToStack() end
                ui.bookmark:gotoBookmark(row.item.page, row.item.pos0)
            else
                self:goTo(row.pageno)
            end
        end,
    }
end

return Contents
