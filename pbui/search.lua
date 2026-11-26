--[[--
The firmware's search, in place of KOReader's search dialogs (the `search` and
`search-results` captures; reader-qml/qml/SearchView.qml):

- The bar (the firmware draws it natively; measured from `search`): across the screen just
  above the keyboard, about dp(56.5) high, over the page faded (#80FFFFFF): a box with a
  3 px border (on the Era Color) holding the magnifier, a line, and the text ("Search" in
  grey while empty), then × in a cell of its own with a 1 px border. The keyboard's Enter
  searches; × or Back closes it.
- The results (SearchView.qml): the page with the first match on it, and a box at the
  bottom right, dp(21) from the edge and dp(5) from the bottom, a dp(2) black border with
  dp(3.2) corners, holding ◀ (btn_arrow_left), the magnifier and ▶ (btn_arrow_right),
  each dp(72) by dp(50.7), split by 1 px lines; pressed, a button is black with its icon
  inverted. ◀ and ▶ go to the previous and next match, the magnifier opens the bar again
  with the text, and a tap anywhere else leaves the search.

Through KOReader, for reflowing books (EPUB and the like): Enter runs KOReader's find all
(case-insensitive, its default search type) and goes to the first match on the page or
after it, as KOReader goes to a result from its list (ReaderSearch:gotoResultsItem); ◀
and ▶ step through the matches one by one, and the one shown is drawn white on black, as
the firmware's (the `search-device-now` capture: only the current match is marked). The
highlight menu's Search does the same.

PDFs keep KOReader's search by page: its results dialog (ReaderSearch:onShowSearchDialog)
is kept from showing and the box takes its place, ◀ and ▶ calling that dialog's own
previous and next, the matches shaded as KOReader shades them.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local InfoMessage = require("ui/widget/infomessage")
local InputText = require("ui/widget/inputtext")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local Draw = require("pbui/draw")
local Theme = require("pbui/theme")

local dp = Theme.dp

local Search = {}

local function px(n) return math.max(1, math.floor(n * Theme.dp_scale / 2.175 + 0.5)) end

local function inside(pos, r)
    return pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

-- The bar ---------------------------------------------------------------------------------

local SearchBar = InputContainer:extend{
    name = "pbui_search_bar",
    -- Gets taps beside the keyboard, as KOReader's input dialogs do
    is_always_active = true,
    text = "",
    on_search = nil,
}

function SearchBar:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.bar_h = px(123)
    self.thick = px(3)
    self.close_w = px(109)
    self.box_w = sw - self.close_w
    self.mag_w = px(115)
    local text_x = px(152)
    self.input = InputText:new{
        text = self.text or "",
        hint = _("Search"),
        face = Theme.face("body_large"),
        width = self.box_w - self.thick - text_x - dp(8),
        bordersize = 0, padding = 0, margin = 0,
        focused = true,
        scroll = false,
        parent = self,
        enter_callback = function() self:search() end,
        -- The keyboard's Enter reads "Search", as the firmware's does here (keyboard.lua)
        pbui_enter_label = _("Search"),
    }
    self[1] = self.input
    self.text_x = text_x
    self:place()
end

function SearchBar:place()
    local kb = self.input:getKeyboardDimen()
    local kb_top = (kb and kb.h > 0) and (self.dimen.h - kb.h) or self.dimen.h
    -- The bar's last row is the keyboard's black top line, as the firmware's
    -- (`stock-keyboard`)
    local overlap = (kb and kb.h > 0) and 1 or 0
    self.bar = Geom:new{ x = 0, y = kb_top - self.bar_h + overlap, w = self.dimen.w, h = self.bar_h }
    local ih = self.input:getSize().h
    self.input_pos = { x = self.text_x, y = self.bar.y + math.floor((self.bar_h - ih) / 2) }
    self.input.dimen = Geom:new{ x = self.input_pos.x, y = self.input_pos.y, w = self.input:getSize().w, h = ih }
    self.close_rect = Geom:new{ x = self.box_w, y = self.bar.y, w = self.close_w, h = self.bar_h }
end

function SearchBar:paintTo(bb)
    if not self.faded then
        Draw.lighten(bb, 0, 0, self.dimen.w, self.bar.y, 0.5)
        self.faded = true
    end
    local b, t = self.bar, self.thick
    Draw.fill(bb, b.x, b.y, b.w, b.h, Theme.WHITE)
    -- The box: magnifier, line, text
    bb:paintBorder(b.x, b.y, self.box_w, b.h, t, Theme.BLACK)
    Draw.icon(bb, "search", Geom:new{ x = b.x + t, y = b.y, w = self.mag_w - t, h = b.h })
    Draw.fill(bb, b.x + self.mag_w, b.y + t, 1, b.h - 2 * t, Theme.BLACK)
    self.input:paintTo(bb, self.input_pos.x, self.input_pos.y)
    -- ×, in a cell with a thin border
    local c = self.close_rect
    -- (its lines level with the box's outer edges, `stock-keyboard`)
    Draw.fill(bb, c.x, c.y, c.w, 1, Theme.BLACK)
    Draw.fill(bb, c.x, c.y + c.h - 1, c.w, 1, Theme.BLACK)
    Draw.fill(bb, c.x + c.w - 1, c.y, 1, c.h, Theme.BLACK)
    Draw.icon(bb, self.pressed and "close_inv" or "close", c)
end

function SearchBar:show()
    UIManager:show(self)
    self.input:onShowKeyboard()
    self:place()
    UIManager:setDirty(self, "ui")
end

function SearchBar:close()
    if self.closed then return end
    self.closed = true
    self.input:onCloseKeyboard()
    UIManager:close(self, "ui")
    UIManager:setDirty(nil, "ui")
end

function SearchBar:onClose()
    self:close()
    return true
end

function SearchBar:search()
    local text = self.input:getText() or ""
    if not text:match("%S") then return end
    self:close()
    self.on_search(text)
end

function SearchBar:onTap(_, ges)
    if inside(ges.pos, self.close_rect) then
        self.pressed = true
        UIManager:setDirty(self, function() return "fast", self.close_rect end)
        UIManager:forceRePaint()
        UIManager:scheduleIn(0.1, function() self:onClose() end)
        return true
    end
    if inside(ges.pos, Geom:new{ x = 0, y = self.bar.y, w = self.mag_w, h = self.bar_h }) then
        self:search()
        return true
    end
    -- The page above it: leaves the search, as the firmware's
    if ges.pos.y < self.bar.y then return self:onClose() end
    return true
end

-- The results' box ------------------------------------------------------------------------

local SearchBox = InputContainer:extend{
    name = "pbui_search_box",
    -- Called with "prev", "again", "next"; and when it's left
    on_action = nil,
    on_close = nil,
}

function SearchBox:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    local border = dp(2)
    local cell_w, cell_h = dp(72), dp(50.7)
    local w = 3 * cell_w + 2 + 2 * border
    local h = cell_h + 2 * border
    self.border = border
    self.box = Geom:new{ x = sw - dp(21) - w, y = sh - dp(5) - h, w = w, h = h }
    self.cells = {}
    local x = self.box.x + border
    for i, b in ipairs({ { "prev", "btn_arrow_left" }, { "again", "search" }, { "next", "btn_arrow_right" } }) do
        self.cells[i] = { action = b[1], icon = b[2], rect = Geom:new{ x = x, y = self.box.y + border, w = cell_w, h = cell_h } }
        x = x + cell_w + 1
    end
end

function SearchBox:paintTo(bb)
    local b = self.box
    local r = dp(3.2)
    bb:paintRoundedRect(b.x, b.y, b.w, b.h, Theme.BLACK, r + self.border)
    bb:paintRoundedRect(b.x + self.border, b.y + self.border, b.w - 2 * self.border, b.h - 2 * self.border, Theme.WHITE, r)
    for i, c in ipairs(self.cells) do
        if i > 1 then Draw.fill(bb, c.rect.x - 1, c.rect.y, 1, c.rect.h, Theme.BLACK) end
        if self.pressed == c then
            Draw.fill(bb, c.rect.x, c.rect.y, c.rect.w, c.rect.h, Theme.BLACK)
            Draw.iconInverted(bb, c.icon, c.rect)
        else
            Draw.icon(bb, c.icon, c.rect)
        end
    end
end

function SearchBox:region()
    return self.box
end

function SearchBox:show()
    UIManager:show(self, "ui", self.box)
end

function SearchBox:close()
    if self.closed then return end
    self.closed = true
    UIManager:close(self, "ui", self.box)
end

function SearchBox:onClose()
    self:close()
    if self.on_close then self.on_close() end
    return true
end

function SearchBox:onTap(_, ges)
    for _, c in ipairs(self.cells) do
        if inside(ges.pos, c.rect) then
            self.pressed = c
            UIManager:setDirty(self, function() return "fast", c.rect end)
            UIManager:forceRePaint()
            UIManager:scheduleIn(0.1, function()
                self.pressed = nil
                UIManager:setDirty(self, function() return "ui", c.rect end)
                self.on_action(c.action)
            end)
            return true
        end
    end
    if inside(ges.pos, self.box) then return true end
    -- Anywhere else leaves the search (its MouseArea's onReleased)
    return self:onClose()
end

function SearchBox:onHold(_, ges)
    if inside(ges.pos, self.box) then return true end
    return self:onClose()
end

SearchBox.onSwipe = SearchBox.onHold

function SearchBox:onSetDimensions()
    return self:onClose()
end

-- Through KOReader ------------------------------------------------------------------------

-- KOReader's results dialog's previous and next buttons (ReaderSearch:onShowSearchDialog
-- builds them in this order, reversed for a mirrored layout)
local function dialogButtons(rs)
    local row = rs.search_dialog and rs.search_dialog.buttons and rs.search_dialog.buttons[1]
    if not row or #row < 7 then return nil end
    if rs.ui.view:shouldInvertBiDiLayoutMirroring() then
        return row[7].callback, row[2].callback
    end
    return row[2].callback, row[7].callback
end

--- The bar, with text to start from (empty for a new search)
function Search.showBar(ui, text)
    SearchBar:new{
        text = text,
        on_search = function(t) Search.find(ui, t) end,
    }:show()
end

-- Reflowing books: the matches, stepped through one by one ------------------------------

-- The match shown, white on black. Inverted in a buffer of its own, not on the screen's
-- (draw.lua, "Two device pitfalls", 2)
local function paintMatch(ui, bb)
    local m = ui.pbui_search
    if not (m and m.current) then return end
    local item = m.results[m.current]
    local boxes = ui.document:getScreenBoxesFromPositions(item.start, item["end"], true)
    for _, box in ipairs(boxes or {}) do
        local x, y, w, h = bb:getBoundedRect(box.x, box.y, box.w, box.h)
        if w > 0 and h > 0 then
            local tmp = Draw.buffer(w, h, bb)
            Draw.blitFrom(tmp, bb, 0, 0, x, y, w, h)
            tmp:invertRect(0, 0, w, h)
            Draw.blitFrom(bb, tmp, x, y, 0, 0, w, h)
            tmp:free()
        end
    end
end

local function goToMatch(ui, index, first)
    local m = ui.pbui_search
    local item = m.results[index]
    m.current = index
    if first then ui.link:addCurrentLocationToStack() end
    ui.rolling:onGotoXPointer(item.start)
    UIManager:setDirty(ui.dialog, "ui")
end

local function stepMatch(ui, step)
    local m = ui.pbui_search
    local index = m.current + step
    if index < 1 or index > #m.results then
        local Notification = require("ui/widget/notification")
        UIManager:show(Notification:new{
            text = step < 0 and _("No results on preceding pages") or _("No results on following pages"),
        })
        return
    end
    goToMatch(ui, index)
end

local function endSearch(ui)
    if ui.pbui_search then
        ui.pbui_search = nil
        UIManager:setDirty(ui.dialog, "ui")
    end
end

-- All the matches, then the first on the page or after it
local function findAll(ui, text)
    local rs = ui.search
    local doc = ui.document
    local info = InfoMessage:new{ text = _("Searching…") }
    UIManager:show(info)
    UIManager:forceRePaint()
    local results = doc:findAllText(text, true, 0, rs.findall_max_hits or 5000, false, rs.current_search_type.flags)
    UIManager:close(info)
    if not (results and results[1]) then
        UIManager:show(InfoMessage:new{ text = _("No results in the document"), timeout = 2 })
        return
    end
    local page = ui:getCurrentPage()
    local first
    for i, r in ipairs(results) do
        if (doc:getPageFromXPointer(r.start) or 0) >= page then
            first = i
            break
        end
    end
    ui.pbui_search = { text = text, results = results }
    goToMatch(ui, first or 1, true)
    local box
    box = SearchBox:new{
        on_action = function(action)
            if action == "prev" then stepMatch(ui, -1)
            elseif action == "next" then stepMatch(ui, 1)
            elseif action == "again" then
                box:onClose()
                Search.showBar(ui, text)
            end
        end,
        on_close = function() endSearch(ui) end,
    }
    box:show()
end

--- Searches forward from the page, as KOReader's search dialog's forward does
function Search.find(ui, text)
    local rs = ui.search
    rs.ui.doc_settings:saveSetting("fulltext_search_last_search_text", text)
    rs.last_search_text = text
    rs.start_page = ui.paging and rs.view.state.page or ui.document:getXPointer()
    rs.case_insensitive = true
    rs.whole_words = false
    rs.current_search_type = rs.default_search_type
    rs.last_search_hash = nil
    if ui.rolling then
        findAll(ui, text)
    else
        rs:onShowSearchDialog(text, 0, rs.current_search_type, true)
    end
end

function Search.install(ui)
    local rs = ui.search
    if not rs or rs.pbui_search then return end
    rs.pbui_search = true

    -- The toolbar's search: the bar
    rs.onShowFulltextSearchInput = function(_, search_string)
        Search.showBar(ui, search_string)
        return true
    end

    -- The highlight menu's Search: the same
    local own_search_text = rs.searchText
    rs.searchText = function(s, text)
        if not ui.rolling then return own_search_text(s, text) end
        ui.highlight:clear()
        Search.find(ui, text)
    end

    -- The match shown, drawn with the page
    ui.view:registerViewModule("pbui_search_match", {
        paintTo = function(_, bb) paintMatch(ui, bb) end,
    })

    -- KOReader's results dialog (PDFs): kept from showing, the box in its place
    local own_dialog = rs.onShowSearchDialog
    rs.onShowSearchDialog = function(s, text, ...)
        local real_show = UIManager.show
        local held
        UIManager.show = function(um, widget, ...)
            if widget ~= nil and widget == s.search_dialog then
                held = widget
                return
            end
            return real_show(um, widget, ...)
        end
        local ok, err = pcall(own_dialog, s, text, ...)
        UIManager.show = real_show
        if not ok then error(err) end
        if not held then return true end -- shown later (a slow search): KOReader's own
        local prev, next = dialogButtons(s)
        if not (prev and next) then
            real_show(UIManager, held)
            return true
        end
        local box
        box = SearchBox:new{
            on_action = function(action)
                if action == "prev" then prev()
                elseif action == "next" then next()
                elseif action == "again" then
                    box:onClose()
                    Search.showBar(ui, text)
                end
            end,
            on_close = function() s:restorePageView() end,
        }
        box:show()
        return true
    end
end

return Search
