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

Bookmarks: each "Bookmark" (or its name once renamed) and its page; a tap goes there. A long
press (`bookmarks-tab-hold`): the firmware's text menu beside the row, Open | Rename |
Delete. Rename is the firmware's input bar (inputbar.lua; `bookmarks-tab-rename`), the name
kept as KOReader's bookmark text, marked edited; Delete is KOReader's own (removeItem), with
nothing asked. Screenshot notes, page bookmarks to KOReader, aren't listed.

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
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local Screen = Device.screen

local Annotations = require("pbui/notes/annotations")
local BookInfoTab = require("pbui/contents/bookinfotab")
local BookTitle = require("pbui/base/booktitle")
local Choice = require("pbui/widgets/choice")
local Draw = require("pbui/base/draw")
local InputBar = require("pbui/widgets/inputbar")
local NotesTab = require("pbui/contents/notestab")
local Overlay = require("pbui/base/overlay")
local RowList = require("pbui/widgets/rowlist")
local StatusBar = require("pbui/reader/statusbar")
local TextSizePanel = require("pbui/widgets/textsizepanel")
local Theme = require("pbui/base/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local SIDE = 18 -- separatorSideOffset
local INDENT = 24 -- a contents level
-- The pressed frame (Frame.qml): the shared controls' defaultBorderThickness, 6 pixels
local FRAME = 6

-- The screen ----------------------------------------------------------------------------

local Contents = Overlay:extend {
    name = "pbui_contents",
    ui = nil,
    -- The tab to open on: "contents", "bookmarks", "notes" or "info"
    tab = "contents",
    -- Opens the system panel, from the status bar's handle
    open_panel = nil,
}

function Contents:init()
    self.covers_fullscreen = true
    self.status_bar = StatusBar:new { width = Screen:getWidth(), owner = self }
    self:keys { Close = "Back" }
    self.tabs = {
        { id = "contents", icon = "list_menu", title = _("Contents"), list = self:contentsList() },
        {
            id = "bookmarks",
            icon = "audio_book_bookmark_white",
            title = _("Bookmarks"),
            list = self:bookmarksList(),
        },
        { id = "notes", icon = "note", title = _("Notes"), list = NotesTab:new { ui = self.ui } },
        {
            id = "info",
            icon = "info",
            title = _("Book info"),
            list = BookInfoTab:new { ui = self.ui },
        },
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
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }
    if self.status_bar.width ~= w then
        self.status_bar = StatusBar:new { width = w, owner = self }
    end
    local icon = Theme.icon_size
    local header_y = Theme.status_bar_height + Theme.line
    self.header = Geom:new { x = 0, y = header_y, w = w, h = Theme.status_bar_height_panel }
    self.back_rect = Theme.headerIconRect(dp(10), header_y)
    self.header_line_y = header_y + self.header.h - Theme.line
    -- The tabs, as high as the header, sharing the width
    local tabs_y = self.header_line_y + Theme.line
    local tabs_h = math.max(icon, Theme.status_bar_height_panel)
    local x = 0
    for i, t in ipairs(self.tabs) do
        local tw = math.floor(w * i / #self.tabs) - x
        t.rect = Geom:new { x = x, y = tabs_y, w = tw, h = tabs_h }
        x = x + tw
    end
    self.tabs_line_y = tabs_y + tabs_h - Theme.line
    self.body = Geom:new {
        x = 0,
        y = self.tabs_line_y + Theme.line,
        w = w,
        h = h - self.tabs_line_y - Theme.line,
    }
    local list = self.tabs[self.current].list
    if list then list:layout(self.body) end
    -- A tab showing a picture (Book info's cover) asks for dithered refreshes, as KOReader's
    -- ImageWidget does. On colour PocketBooks that hint is what has KOReader run InkView's
    -- adjustAreaDefault() over the screen before refreshing it: the saturation and
    -- brightness boost the firmware gives covers, without which they look washed out.
    self.dithered = (list and list.hasPicture and list:hasPicture()) or nil
    if self.size_panel then self.size_panel:layout() end
    self:layoutTargets()
    self:listen { "tap", "hold", "pan", "pan_release", "swipe", "hold_pan", "hold_release" }
end

-- What a tap takes, in the order they're tried: the status bar's handle, the back chevron,
-- the tab's header buttons, then the tabs. Laid out again with each tab (selectTab), as the
-- buttons are the tab's. While the size panel is open over the header and the tabs it takes
-- every tap there, so the back, the buttons and the tabs give way to it; its own buttons and
-- the list's controls come after (controlAt). The tabs show no press, as the firmware's
-- (TabButton.qml).
function Contents:layoutTargets()
    local function no_panel()
        return not self.size_panel
    end
    self.targets = {
        {
            rect = self.status_bar:getHandleArea(),
            plain = true,
            action = function()
                if self.open_panel then
                    self.open_panel(function()
                        self:onClose()
                    end)
                end
            end,
        },
        {
            id = true,
            rect = self.back_rect,
            field = "pressed_back",
            enabled = no_panel,
            action = function()
                self:onClose()
            end,
        },
    }
    for _i, button in ipairs(self:headerButtons()) do
        table.insert(self.targets, {
            id = button.id,
            rect = button.rect,
            field = "pressed_header",
            enabled = no_panel,
            action = function()
                self:headerButton(button)
            end,
        })
    end
    for i, tab in ipairs(self.tabs) do
        table.insert(self.targets, {
            rect = tab.rect,
            plain = true,
            enabled = no_panel,
            action = function()
                self:selectTab(i)
            end,
        })
    end
end

--- Opens the notes' text size panel over the header for a list with textSize() and
--- setTextSize(step, keep).
function Contents:openSizePanel(list)
    self.size_panel = TextSizePanel:new { screen = self, list = list }
    self:redraw(self.size_panel:area())
end

-- The tab's own buttons at the header's right (the notes' filter, sort and text size:
-- NotesTab.qml's headerRow, pixelsFromDesign(20) from the edge, 12 apart). Asked of the tab
-- each time: their look follows its state
function Contents:headerButtons()
    local list = self.tabs[self.current].list
    if not (list and list.headerButtons) then return {} end
    local icon = Theme.icon_size
    local header_rect = self.header
    local buttons = list:headerButtons()
    local button_x = self.dimen.w - fd(20)
    for i = #buttons, 1, -1 do
        button_x = button_x - icon
        buttons[i].rect = Geom:new {
            x = button_x,
            y = header_rect.y + math.floor((header_rect.h - icon) / 2),
            w = icon,
            h = icon,
        }
        button_x = button_x - fd(12)
    end
    return buttons
end

function Contents:paintTo(bb, x, y)
    local w = self.dimen.w
    local list = self.tabs[self.current].list
    if list then list:paintTo(bb) end

    -- Over the list's rows scrolled up past its top: the status bar, header and tabs
    self.status_bar:paintTo(bb, 0, 0)
    local header_rect = self.header
    Draw.fill(bb, 0, header_rect.y, w, self.body.y - header_rect.y, Theme.WHITE)
    Draw.icon(bb, self.pressed_back and "back_inv" or "back", self.back_rect)
    local title = (self.tabs[self.current].title .. " / " .. BookTitle.of(self.ui)):upper()
    local face = Theme.face("body")
    local left = self.back_rect.x + self.back_rect.w
    local right = w - left
    local header_buttons = self:headerButtons()
    if header_buttons[1] then right = header_buttons[1].rect.x - fd(12) end
    local title_w = Draw.textWidth(title, face)
    local center_x = math.floor(w / 2)
    local header_h = header_rect.h - Theme.line
    if title_w <= 2 * math.min(center_x - left, right - center_x) then
        Draw.text(bb, title, face, Geom:new { x = 0, y = header_rect.y, w = w, h = header_h })
    else
        Draw.text(
            bb,
            title,
            face,
            Geom:new { x = left, y = header_rect.y, w = right - left, h = header_h },
            "left"
        )
    end
    -- The tab's buttons: inverted in a black circle while their popup is open
    for _index, button in ipairs(header_buttons) do
        local rect = button.rect
        if button.inverted or self.pressed_header == button.id then
            Draw.iconInvertedCircle(bb, button.icon, rect)
        else
            Draw.icon(bb, button.icon, rect)
        end
        if button.badge then
            -- A colour's spot at the icon's top left (the firmware's small_circle)
            Draw.circle(bb, rect.x + dp(14), rect.y + dp(14), dp(7), button.badge)
        end
    end
    Draw.fill(bb, 0, self.header_line_y, w, Theme.line, Theme.BLACK)

    for i, tab in ipairs(self.tabs) do
        Draw.icon(bb, tab.icon, tab.rect)
        if i == self.current then
            -- dp(2.13) of a line twice as thick with rounded ends: rounded on top only
            local thickness = dp(4 * 0.53333)
            local inner = dp(8 * 0.53333)
            local line_y = tab.rect.y + tab.rect.h - 1 - thickness
            Draw.roundedRect(
                bb,
                tab.rect.x,
                line_y,
                tab.rect.w,
                inner,
                Theme.BLACK,
                math.floor(inner / 2)
            )
            Draw.fill(
                bb,
                tab.rect.x,
                line_y + thickness,
                tab.rect.w,
                inner - thickness + 1,
                Theme.WHITE
            )
        end
    end
    Draw.fill(bb, 0, self.tabs_line_y, w, Theme.line, Theme.BLACK)
    if self.size_panel then self.size_panel:paintTo(bb) end
end

function Contents:show()
    UIManager:show(self, "ui")
end

function Contents:onClose()
    if self.size_panel then
        self.size_panel.list:setTextSize(nil)
        self.size_panel = nil
    end
    for _index, t in ipairs(self.tabs) do
        if t.list then
            t.list:cancel()
            if t.list.free then t.list:free() end
        end
    end
    UIManager:close(self, "ui")
    return true
end

function Contents:onSetDimensions()
    for _index, t in ipairs(self.tabs) do
        if t.list then t.list:cancel() end
    end
    self:layout()
    self:redraw(self.dimen, "full")
end

-- Leaves for a place in the book
function Contents:goTo(page, xpointer)
    self:onClose()
    if self.ui.link then self.ui.link:addCurrentLocationToStack() end
    if xpointer and self.ui.rolling then
        -- No marker_xp: KOReader's marker (a black box at the line, a second) isn't the
        -- firmware's
        self.ui:handleEvent(Event:new("GotoXPointer", xpointer))
    else
        self.ui:handleEvent(Event:new("GotoPage", page))
    end
end

function Contents:selectTab(i)
    if i == self.current then return end
    local list = self.tabs[self.current].list
    if list then list:cancel() end
    self.current = i
    local shown = self.tabs[i].list
    if shown and shown.onShown then shown:onShown() end
    self:layout()
    self:redraw()
end

-- A header button of the tab's: the font size opens the size panel, the rest are the tab's
function Contents:headerButton(button)
    local list = self.tabs[self.current].list
    if button.id == "font" and list and list.setTextSize then
        self:openSizePanel(list)
    elseif list and list.onHeaderButton then
        list:onHeaderButton(button.id, button.rect)
    end
end

-- The pressable controls (Overlay:controlAt): the size panel's while it's open over the
-- header, then the targets' (the back chevron, the tab's header buttons), then the tab's
-- list's
function Contents:controlAt(pos)
    local panel = self.size_panel
    if panel then
        local c = panel:controlAt(pos)
        if c or pos:intersectWith(panel:area()) then return c end
    end
    local c = Overlay.controlAt(self, pos)
    if c then return c end
    local list = self.tabs[self.current].list
    return list and list.controlAt and list:controlAt(pos) or nil
end

-- What's left after the targets: the size panel's buttons and the list's controls, the size
-- panel's slider (which takes the rest of its area), the list's own taps. A tap anywhere is taken
function Contents:onTapElse(pos)
    if self:tapControl(pos) then return true end
    if self.size_panel and self.size_panel:onTap(pos) then return true end
    local list = self.tabs[self.current].list
    if list and list.onTap then list:onTap(pos) end
    return true
end

local function forward(method)
    return function(self, _args, ges)
        local list = self.tabs[self.current].list
        if list then list[method](list, ges) end
        return true
    end
end
local forwardPan, forwardRelease = forward("onPan"), forward("onPanRelease")

-- A drag that starts on the size panel's slider moves it (textsizepanel.lua)
function Contents:onPan(arg, ges)
    if self.size_panel and self.size_panel:onPan(ges) then return true end
    return forwardPan(self, arg, ges)
end

function Contents:onPanRelease(arg, ges)
    if self.size_panel and self.size_panel:onPanRelease() then return true end
    return forwardRelease(self, arg, ges)
end
Contents.onHoldPan = Contents.onPan
Contents.onHoldRelease = Contents.onPanRelease

function Contents:onSwipe(_args, ges)
    local list = self.tabs[self.current].list
    if list and list:onSwipe(ges) then return true end
    return true
end

-- A long press: the tab's, if it has one for it (the notes' row menu)
function Contents:onHold(_args, ges)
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
-- plus and minus; their "_inv" while pressed; on the current chapter's black, inverted). They start
-- closed, but for those the current chapter is in, as in the firmware; the button along the bottom
-- opens them all, or once they're all open, closes them.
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
            local entry = {
                index = i,
                title = item.title,
                page = item.page,
                xpointer = item.xpointer,
                depth = depth,
            }
            parents[depth] = entry
            entry.parent = depth > 1 and parents[depth - 1] or nil
            if entry.parent then entry.parent.has_children = true end
            entries[i] = entry
        end
        current = #entries > 0 and toc:getTocIndexByPage(ui:getCurrentPage()) or nil
        expanded = {}
        local e = current and entries[current] and entries[current].parent
        while e do
            expanded[e] = true
            e = e.parent
        end
    end

    local function visible(entry)
        local parent = entry.parent
        while parent do
            if not expanded[parent] then return false end
            parent = parent.parent
        end
        return true
    end

    local function anyClosed()
        for _index, e in ipairs(entries) do
            if e.has_children and not expanded[e] then return true end
        end
        return false
    end

    local function iconRect(row, row_rect)
        local icon = Theme.icon_size
        return Geom:new {
            x = dp(SIDE) + dp(10) + (row.depth - 1) * dp(INDENT),
            y = row_rect.y,
            w = icon,
            h = row_rect.h - Theme.line,
        }
    end

    list = RowList:new {
        rows = function()
            if not entries then load() end
            local rows = {}
            for _index, e in ipairs(entries) do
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
        paintRow = function(bb, row, row_rect, pressed)
            local side = dp(SIDE)
            local is_current = current ~= nil and row.index == current
            if is_current then
                Draw.fill(bb, side, row_rect.y, row_rect.w - 2 * side, row_rect.h, Theme.BLACK)
            end
            local body_h = row_rect.h - Theme.line
            if row.has_children then
                local name = (expanded[row] and "minus" or "plus")
                    .. (pressed == "icon" and "_inv" or "")
                if is_current then
                    Draw.iconInverted(bb, name, iconRect(row, row_rect))
                else
                    Draw.icon(bb, name, iconRect(row, row_rect))
                end
            end
            local text_x = side + side + dp(10) + dp(50) + (row.depth - 1) * dp(INDENT) + dp(8)
            local page_right = row_rect.w - side - side - dp(24)
            local page = tostring(row.page or "")
            if ui.pagemap and ui.pagemap:wantsPageLabels() and row.xpointer then
                page = ui.pagemap:getXPointerPageLabel(row.xpointer, true) or page
            end
            local page_w = Draw.textWidth(page, Theme.face("body"))
            rowText(
                bb,
                page,
                Geom:new { x = page_right - page_w, y = row_rect.y, w = page_w, h = body_h },
                "right",
                is_current
            )
            local title_w = page_right - page_w - dp(8) - text_x
            rowText(
                bb,
                row.title or "",
                Geom:new { x = text_x, y = row_rect.y, w = title_w, h = body_h },
                "left",
                is_current
            )
            if pressed == "row" then
                local frame = FRAME
                bb:paintBorder(
                    side,
                    row_rect.y,
                    row_rect.w - 2 * side,
                    body_h,
                    frame,
                    is_current and Theme.WHITE or Theme.BLACK
                )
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
            for _index, e in ipairs(entries) do
                if e.has_children then
                    nested = true
                    break
                end
            end
            if not nested then return nil end
            return anyClosed() and _("Expand all") or _("Collapse all")
        end,
        press_button = function()
            local open = anyClosed()
            for _index, e in ipairs(entries) do
                if e.has_children then expanded[e] = open or nil end
            end
            list:refresh()
        end,
    }
    return list
end

-- A bookmark's name: "Bookmark" until it's renamed (KOReader keeps the name as its text,
-- marked edited, as its own Edit highlighted text does)
local function bookmarkName(item)
    return item.text_edited and item.text or _("Bookmark")
end

-- Rename (the `bookmarks-tab-rename` capture): the firmware's input bar with the name, all
-- selected
function Contents:renameBookmark(item, list)
    InputBar.rename {
        text = bookmarkName(item),
        on_enter = function(text)
            Annotations.renameBookmark(self.ui, item, text)
            list:refresh()
        end,
    }
end

function Contents:bookmarksList()
    local ui = self.ui
    return RowList:new {
        rows = function()
            local rows = {}
            local annotation = ui.annotation
            if not annotation or not ui.bookmark then return rows end
            for _index, item in ipairs(annotation.annotations or {}) do
                -- A screenshot note is a page bookmark to KOReader, but not one here
                if ui.bookmark.getBookmarkType(item) == "bookmark" and not item.pbui_snapshot then
                    local pageno = item.pageno
                        or (ui.rolling and ui.document:getPageFromXPointer(item.page) or item.page)
                    table.insert(rows, {
                        item = item,
                        pageno = pageno,
                        label = ui.bookmark:getBookmarkPageString(item.page),
                    })
                end
            end
            table.sort(rows, function(a, b)
                return (a.pageno or 0) < (b.pageno or 0)
            end)
            return rows
        end,
        -- The firmware's message (the `bookmarks-tab-empty` capture)
        empty = { header = _("There are no bookmarks yet.") },
        paintRow = function(bb, row, row_rect, pressed)
            local side = dp(SIDE)
            local icon = Theme.icon_size
            local body_h = row_rect.h - Theme.line
            local icon_rect = Geom:new { x = side + dp(10), y = row_rect.y, w = icon, h = body_h }
            Draw.icon(bb, "bookmark_on", icon_rect)
            local page = tostring(row.label or row.pageno or "")
            local page_right = row_rect.w - side - dp(24)
            local page_w = Draw.textWidth(page, Theme.face("body"))
            rowText(
                bb,
                page,
                Geom:new { x = page_right - page_w, y = row_rect.y, w = page_w, h = body_h },
                "right"
            )
            local text_x = icon_rect.x + icon + dp(8)
            rowText(
                bb,
                bookmarkName(row.item),
                Geom:new {
                    x = text_x,
                    y = row_rect.y,
                    w = page_right - page_w - dp(8) - text_x,
                    h = body_h,
                },
                "left"
            )
            if pressed then
                bb:paintBorder(side, row_rect.y, row_rect.w - 2 * side, body_h, FRAME, Theme.BLACK)
            end
        end,
        -- A long press (the `bookmarks-tab-hold` capture): the firmware's text menu beside
        -- the row, Open | Rename | Delete; its Delete asks nothing first (user, 2026-12-02)
        hold = function(row, rect, done)
            local list = self.tabs[self.current].list
            Choice
                :new({
                    row = rect,
                    plain = true,
                    fit = true,
                    choices = {
                        {
                            text = _("Open"),
                            callback = function()
                                done()
                                list.select(row)
                            end,
                        },
                        {
                            text = _("Rename"),
                            callback = function()
                                done()
                                self:renameBookmark(row.item, list)
                            end,
                        },
                        {
                            text = _("Delete"),
                            callback = function()
                                done()
                                local index = Annotations.indexOf(ui.highlight, row.item)
                                if index then ui.bookmark:removeItem(row.item, index) end
                                list:refresh()
                            end,
                        },
                    },
                    on_cancel = done,
                })
                :show()
        end,
        select = function(row)
            if ui.bookmark.gotoBookmark then
                self:onClose()
                if ui.link then ui.link:addCurrentLocationToStack() end
                ui.bookmark:gotoBookmark(row.item.page) -- no marker (see goTo)
            else
                self:goTo(row.pageno)
            end
        end,
    }
end

return Contents
