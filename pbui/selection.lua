--[[--
Selecting text as the firmware's reader does: a long press on a word, or a selection
dragged out, opens the selection popup (selectionpopup.lua), never KOReader's dialog or
straight to the dictionary; a long press or tap on a highlight opens it for that highlight,
with a bin. The selected text loses KOReader's grey fill, as the firmware marks a selection
only with its bar and handles.

What the popup does, through ReaderHighlight:
- a colour highlights the selection in it (and makes it the colour ringed next time, as the
  firmware remembers its marker colour), or recolours a highlight;
- comment highlights it and opens KOReader's note editor (or edits a highlight's note);
- ··· opens KOReader's own menu for it, as the firmware's popup menu and without what the
  popup already does (Highlight, Add note, Dictionary): Select, Copy, Wikipedia,
  Translate, Search (in the book), Share and what other plugins add; for a highlight,
  its Style and Details first;
- web search opens a Google search in the browser, dictionary looks it up;
- the bin deletes a highlight.

KOReader's "long-press on text" action is respected if it isn't "ask" (its default): then
a selection does what that says.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local util = require("util")
local _ = require("gettext")
local C_ = _.pgettext
local Screen = Device.screen

local Choice = require("pbui/choice")
local SelectionPopup = require("pbui/selectionpopup")

local Selection = {}

-- The firmware's four marker colours (blue, pink, yellow, green on the Era Color), by
-- KOReader's names for its nearest colours
Selection.COLORS = { "blue", "purple", "yellow", "green" }

local function screenBoxes(hl, boxes, page)
    local out = {}
    for _, box in ipairs(boxes or {}) do
        local r = hl.view:pageToScreenTransform(page, box)
        if r then table.insert(out, r) end
    end
    return out
end

local function inside(pos, box)
    return pos.x >= box.x and pos.x < box.x + box.w and pos.y >= box.y and pos.y < box.y + box.h
end

-- The highlight under a point on the page, if any
local function highlightAt(hl, page_pos)
    for _, box in ipairs(hl.view.highlight.visible_boxes or {}) do
        if inside(page_pos, box.rect) then return box.index end
    end
end

local function webSearch(text)
    if not (text and Device:canOpenLink()) then return end
    Device:openLink("https://www.google.com/search?q=" .. util.urlEncode(util.cleanupSelectedText(text)))
end

-- KOReader's highlight menu items the popup does itself: the colours, comment, dictionary
local IN_POPUP = { ["02_highlight"] = true, ["04_add_note"] = true, ["06_dictionary"] = true }

--- ···: KOReader's highlight menu, its items from ReaderHighlight's own list (so other
--- plugins' are there too), shown as the firmware's popup menu over where the popup was.
--- For a highlight (index), as KOReader's highlight dialog does for its "…".
function Selection.moreMenu(hl, index, near)
    local choices, actions = {}, {}
    local function add(text, callback)
        table.insert(choices, { text = text })
        table.insert(actions, callback)
    end
    if index then
        local item = hl.ui.annotation.annotations[index]
        hl.selected_text = util.tableDeepCopy(item)
        add(C_("Highlight", "Style"), function() hl:editHighlightStyle(index) end)
        add(_("Details"), function() hl.ui.bookmark:showBookmarkDetails(index) end)
    end
    for id, make in ffiUtil.orderedPairs(hl._highlight_buttons) do
        if not IN_POPUP[id] then
            local b = make(hl, index)
            local shown = not b.show_in_highlight_dialog_func or b.show_in_highlight_dialog_func()
            if shown and b.enabled ~= false and b.callback then
                add(b.text, b.callback)
            end
        end
    end
    local function done()
        if index then hl.selected_text = nil else hl:clear() end
    end
    if #choices == 0 then return done() end
    Choice:new{
        choices = choices,
        plain = true,
        area = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() },
        center = near,
        on_choose = function(i) actions[i]() end,
        on_cancel = done,
    }:show()
end

local function popup(hl, args)
    if hl.pbui_popup then hl.pbui_popup:close() end
    local hl_panel
    local p = SelectionPopup:new{
        boxes = args.boxes,
        existing = args.existing,
        has_note = args.has_note,
        colors = Selection.COLORS,
        current_color = args.color,
        paint_color = function(name) return hl:getHighlightColor(name, nil, true) end,
        on_action = function(...)
            hl.pbui_popup = nil
            hl.pbui_last_panel = hl_panel
            args.on_action(...)
        end,
        on_dismiss = function()
            hl.pbui_popup = nil
            if args.on_dismiss then args.on_dismiss() end
        end,
    }
    hl_panel = p.panel
    hl.pbui_popup = p
    p:show()
    return p
end

--- The popup for the current selection
function Selection.showForSelection(hl, original_menu)
    local sel = hl.selected_text
    if not sel then return end
    local page = sel.pos0 and type(sel.pos0) == "table" and sel.pos0.page or nil
    local boxes = screenBoxes(hl, sel.sboxes or sel.pboxes, page)
    if #boxes == 0 then return original_menu(hl) end
    -- No fill on the selection: only the popup's marks show it
    if hl.ui.rolling then
        hl.ui.document:clearSelection()
    else
        hl.view.highlight.temp = {}
    end
    UIManager:setDirty(hl.dialog, "ui")
    popup(hl, {
        boxes = boxes,
        color = hl.view.highlight.saved_color,
        on_action = function(action, color)
            if action == "color" then
                sel.color = color
                hl.view.highlight.saved_color = color
                G_reader_settings:saveSetting("highlight_color", color)
                hl:saveHighlight(true)
                hl:clear()
            elseif action == "comment" then
                hl:addNote()
            elseif action == "more" then
                Selection.moreMenu(hl, nil, hl.pbui_last_panel)
            elseif action == "web" then
                webSearch(sel.text)
                hl:clear()
            elseif action == "dictionary" then
                hl:lookupDict()
            end
        end,
        on_dismiss = function() hl:clear() end,
    })
end

--- The popup for a highlight
function Selection.showForHighlight(hl, index, original_dialog)
    local item = hl.ui.annotation.annotations[index]
    if not item then return end
    local page = hl.ui.paging and item.pos0.page or nil
    local boxes = screenBoxes(hl, hl:getHighlightVisibleBoxes(index), page)
    if #boxes == 0 then return original_dialog(hl, index) end
    popup(hl, {
        boxes = boxes,
        existing = true,
        has_note = item.note ~= nil and item.note ~= "",
        color = item.color,
        on_action = function(action, color)
            if action == "color" then
                -- As ReaderHighlight:editHighlightColor
                hl:writePdfAnnotation("delete", item)
                item.color = color
                if hl.ui.paging then
                    hl:writePdfAnnotation("save", item)
                    if item.note then hl:writePdfAnnotation("content", item, item.note) end
                end
                UIManager:setDirty(hl.dialog, "ui")
                hl.ui:handleEvent(Event:new("AnnotationsModified", { item }))
            elseif action == "comment" then
                hl:editNote(index)
            elseif action == "more" then
                Selection.moreMenu(hl, index, hl.pbui_last_panel)
            elseif action == "web" then
                webSearch(item.text)
            elseif action == "dictionary" then
                hl.ui.dictionary:onLookupWord(util.cleanupSelectedText(item.text), false, boxes)
            elseif action == "delete" then
                hl:deleteHighlight(index)
            end
        end,
    })
end

--- Hooks the reader's ReaderHighlight
function Selection.install(ui)
    local hl = ui.highlight
    if not hl or hl.pbui_selection then return end
    hl.pbui_selection = true
    local original_menu = hl.onShowHighlightMenu
    local original_dialog = hl.showHighlightDialog
    local original_note_or_dialog = hl.showHighlightNoteOrDialog
    local original_release = hl.onHoldRelease

    -- A selection's menu (KOReader's "ask" action), unless it's for extending a highlight
    hl.onShowHighlightMenu = function(h, index)
        if index or not h.selected_text then return original_menu(h, index) end
        Selection.showForSelection(h, original_menu)
        return true
    end

    -- A tap on a highlight: its popup, or KOReader's note viewer if it has a note (which
    -- shows the note, with its own way to the highlight's dialog)
    hl.showHighlightNoteOrDialog = function(h, index)
        local item = h.ui.annotation.annotations[index]
        if item and item.note then return original_note_or_dialog(h, index) end
        return Selection.showForHighlight(h, index, original_dialog)
    end

    hl.onHoldRelease = function(h, arg, ges)
        if not h.select_mode and h.is_word_selection and h.hold_pos and not h.clear_id then
            -- A long press on a highlight: that highlight's popup
            local index = highlightAt(h, h.hold_pos)
            if index then
                h:_resetHoldTimer(true)
                h:clear()
                Selection.showForHighlight(h, index, original_dialog)
                return true
            end
            -- A long press on a word: the popup, not the dictionary
            h.is_word_selection = false
        end
        return original_release(h, arg, ges)
    end
end

return Selection
