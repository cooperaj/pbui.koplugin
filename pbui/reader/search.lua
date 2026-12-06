--[[--
The firmware's search, in place of KOReader's search dialogs (the `search` and
`search-results` captures; reader-qml/qml/SearchView.qml):

- The bar: the firmware's input bar (inputbar.lua) with the magnifier, "Search" in grey
  while empty; the keyboard's Enter (labelled Search) or the magnifier searches; × or Back
  closes it.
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
local InfoMessage = require("ui/widget/infomessage")
local PbMessage = require("pbui/widgets/pbmessage")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local Draw = require("pbui/base/draw")
local InputBar = require("pbui/widgets/inputbar")
local Notification = require("ui/widget/notification")
local Overlay = require("pbui/base/overlay")
local Patch = require("pbui/base/patch")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local Search = {}

-- The bar ---------------------------------------------------------------------------------

-- The firmware's input bar (inputbar.lua) with the magnifier: Enter or the magnifier searches
local SearchBar = InputBar:extend {
    name = "pbui_search_bar",
    icon = "search",
    -- Called with the text to search for
    on_search = nil,
}

function SearchBar:init()
    self.hint = _("Search")
    -- The keyboard's Enter reads "Search", as the firmware's does here (keyboard.lua)
    self.enter_label = _("Search")
    self.on_enter = function(text)
        self.on_search(text)
    end
    InputBar.init(self)
end

-- The results' box ------------------------------------------------------------------------

local SearchBox = Overlay:extend {
    name = "pbui_search_box",
    -- Called with "prev", "again", "next"; and when it's left
    on_action = nil,
    on_close = nil,
}

function SearchBox:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    self:keys { Close = "Back" }
    local border = dp(2)
    local cell_w, cell_h = dp(72), dp(50.7)
    local w = 3 * cell_w + 2 + 2 * border
    local h = cell_h + 2 * border
    self.border = border
    self.box = Geom:new { x = screen_w - dp(21) - w, y = screen_h - dp(5) - h, w = w, h = h }
    self.cells = {}
    local x = self.box.x + border
    for i, button in ipairs {
        { "prev", "btn_arrow_left" },
        { "again", "search" },
        { "next", "btn_arrow_right" },
    } do
        self.cells[i] = {
            action = button[1],
            icon = button[2],
            rect = Geom:new { x = x, y = self.box.y + border, w = cell_w, h = cell_h },
        }
        x = x + cell_w + 1
    end
    -- Each cell: redrawn, then its action
    self.targets = {}
    for i, cell in ipairs(self.cells) do
        self.targets[i] = {
            id = cell,
            rect = cell.rect,
            action = function()
                self:redraw(cell.rect)
                self.on_action(cell.action)
            end,
        }
    end
    self:listen { "tap", "hold", "swipe" }
end

function SearchBox:paintTo(bb)
    local box = self.box
    Draw.dialogFrame(bb, box, self.border, dp(3.2) + self.border)
    for i, cell in ipairs(self.cells) do
        if i > 1 then Draw.fill(bb, cell.rect.x - 1, cell.rect.y, 1, cell.rect.h, Theme.BLACK) end
        if self.pressed == cell then
            Draw.fill(bb, cell.rect.x, cell.rect.y, cell.rect.w, cell.rect.h, Theme.BLACK)
            Draw.iconInverted(bb, cell.icon, cell.rect)
        else
            Draw.icon(bb, cell.icon, cell.rect)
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

function SearchBox:onTapElse(pos)
    if pos:intersectWith(self.box) then return true end
    -- Anywhere else leaves the search (its MouseArea's onReleased)
    return self:onClose()
end

function SearchBox:onHold(_args, ges)
    if ges.pos:intersectWith(self.box) then return true end
    return self:onClose()
end

SearchBox.onSwipe = SearchBox.onHold

function SearchBox:onSetDimensions()
    return self:onClose()
end

-- Through KOReader ------------------------------------------------------------------------

-- KOReader's results dialog's previous and next buttons (ReaderSearch:onShowSearchDialog
-- builds them in this order, reversed for a mirrored layout)
local function dialogButtons(reader_search)
    local row = reader_search.search_dialog
        and reader_search.search_dialog.buttons
        and reader_search.search_dialog.buttons[1]
    if not row or #row < 7 then return nil end
    if reader_search.ui.view:shouldInvertBiDiLayoutMirroring() then
        return row[7].callback, row[2].callback
    end
    return row[2].callback, row[7].callback
end

--- The bar, with text to start from (empty for a new search)
function Search.showBar(ui, text)
    SearchBar:new({
        text = text,
        on_search = function(t)
            Search.find(ui, t)
        end,
    }):show()
end

-- Reflowing books: the matches, stepped through one by one ------------------------------

-- The match shown, white on black. Inverted in a buffer of its own, not on the screen's
-- (draw.lua, "Two device pitfalls", 2)
local function paintMatch(ui, bb)
    local search_state = ui.pbui.state.search
    if not (search_state and search_state.current) then return end
    local item = search_state.results[search_state.current]
    local boxes = ui.document:getScreenBoxesFromPositions(item.start, item["end"], true)
    for _index, box in ipairs(boxes or {}) do
        Draw.invertRegion(bb, box.x, box.y, box.w, box.h)
    end
end

-- The box of the search's buttons: prev and next step through the matches, "again" opens
-- the bar to search for something else; on_close when it goes
local function showBox(ui, text, prev, next, on_close)
    local box
    box = SearchBox:new {
        on_action = function(action)
            if action == "prev" then
                prev()
            elseif action == "next" then
                next()
            elseif action == "again" then
                box:onClose()
                Search.showBar(ui, text)
            end
        end,
        on_close = on_close,
    }
    box:show()
end

local function goToMatch(ui, index, first)
    local search_state = ui.pbui.state.search
    local item = search_state.results[index]
    search_state.current = index
    if first then ui.link:addCurrentLocationToStack() end
    ui.rolling:onGotoXPointer(item.start)
    UIManager:setDirty(ui.dialog, "ui")
end

local function stepMatch(ui, step)
    local search_state = ui.pbui.state.search
    local index = search_state.current + step
    if index < 1 or index > #search_state.results then
        UIManager:show(Notification:new {
            text = step < 0 and _("No results on preceding pages")
                or _("No results on following pages"),
        })
        return
    end
    goToMatch(ui, index)
end

-- All the matches, then the first on the page or after it
local function findAll(ui, text)
    local reader_search = ui.search
    local doc = ui.document
    local info = InfoMessage:new { text = _("Searching…") }
    UIManager:show(info)
    UIManager:forceRePaint()
    local results = doc:findAllText(
        text,
        true,
        0,
        reader_search.findall_max_hits or 5000,
        false,
        reader_search.current_search_type.flags
    )
    UIManager:close(info)
    if not (results and results[1]) then
        -- The firmware's native notice (capture `search-no-results-stock`), in KOReader's
        -- words: the firmware's "Unable to find anything on your request" is poor English
        PbMessage.notice { text = _("No results in the document") }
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
    ui.pbui.state.search = { text = text, results = results }
    goToMatch(ui, first or 1, true)
    showBox(ui, text, function()
        stepMatch(ui, -1)
    end, function()
        stepMatch(ui, 1)
    end, function()
        if ui.pbui.state.search then
            ui.pbui.state.search = nil
            UIManager:setDirty(ui.dialog, "ui")
        end
    end)
end

--- Searches forward from the page, as KOReader's search dialog's forward does
function Search.find(ui, text)
    local reader_search = ui.search
    reader_search.ui.doc_settings:saveSetting("fulltext_search_last_search_text", text)
    reader_search.last_search_text = text
    reader_search.start_page = ui.paging and reader_search.view.state.page
        or ui.document:getXPointer()
    reader_search.case_insensitive = true
    reader_search.whole_words = false
    reader_search.current_search_type = reader_search.default_search_type
    reader_search.last_search_hash = nil
    if ui.rolling then
        findAll(ui, text)
    else
        reader_search:onShowSearchDialog(text, 0, reader_search.current_search_type, true)
    end
end

function Search.install(ui)
    local reader_search = ui.search
    if not reader_search then return end

    -- The toolbar's search: the bar
    Patch.replace(reader_search, "onShowFulltextSearchInput", function(_self, search_string)
        Search.showBar(ui, search_string)
        return true
    end)

    -- The highlight menu's Search: the same
    Patch.wrap(reader_search, "searchText", function(original, s, text)
        if not ui.rolling then return original(s, text) end
        ui.highlight:clear()
        Search.find(ui, text)
    end)

    -- The match shown, drawn with the page
    ui.view:registerViewModule("pbui_search_match", {
        paintTo = function(_self, bb)
            paintMatch(ui, bb)
        end,
    })

    -- KOReader's results dialog (PDFs): kept from showing, the box in its place
    Patch.wrap(reader_search, "onShowSearchDialog", function(original, instance, text, ...)
        local real_show = UIManager.show
        local held
        UIManager.show = function(manager, widget, ...)
            if widget ~= nil and widget == instance.search_dialog then
                held = widget
                return
            end
            return real_show(manager, widget, ...)
        end
        local ok, err = pcall(original, instance, text, ...)
        UIManager.show = real_show
        if not ok then error(err) end
        if not held then return true end -- shown later (a slow search): KOReader's own
        local prev, next = dialogButtons(instance)
        if not (prev and next) then
            real_show(UIManager, held)
            return true
        end
        showBox(ui, text, prev, next, function()
            instance:restorePageView()
        end)
        return true
    end)
end

return Search
