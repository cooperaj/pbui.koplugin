--[[--
Selecting text as the firmware's reader does: a long press on a word, or a selection
dragged out, opens the selection popup (selectionpopup.lua), never KOReader's dialog or
straight to the dictionary; a long press on a highlight opens it for that highlight, with a
bin, whether or not it has a note (where notes overlap, the plain mark or comment:
Annotations.highlightAt). A tap on a highlight does nothing of its own, as the firmware's.

A selection is marked only by the firmware's bar and handles, from the moment the long
press selects a word: KOReader's grey fill is never drawn (crengine is asked not to draw its
selection, and a PDF's selection boxes aren't painted), and the marks are drawn with the page
(a view module) while KOReader holds a selection, then by the popup while it's open. Only
KOReader's own Select mode, for selections across pages, keeps its fill.

What the popup does, through ReaderHighlight:
- a colour highlights the selection in it (and makes it the colour ringed next time, as the
  firmware remembers its marker colour), or recolours a highlight;
- comment opens the firmware's comment dialog (notedialogs.lua): saved, the selection is
  highlighted with it; for a highlight, its kind's edit (notekinds.lua);
- ··· opens KOReader's own menu for it, as the firmware's popup menu and without what the
  popup already does (Highlight, Add note, Dictionary): Select, Copy, Wikipedia,
  Translate, Search (in the book), Share and what other plugins add; for a highlight,
  its Style and Details first;
- web search opens a Google search in the browser, dictionary looks it up;
- the bin deletes a highlight.

KOReader's "long-press on text" action is respected if it isn't "ask" (its default): then
a selection does what that says.

What the popup changes goes through annotations.lua; this module only hooks KOReader's
ReaderHighlight and runs the popup.
]]

local Device = require("device")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local ffiUtil = require("ffi/util")
local util = require("util")
local C_ = _.pgettext

local Annotations = require("pbui/notes/annotations")
local Choice = require("pbui/widgets/choice")
local NoteDialogs = require("pbui/notes/notedialogs")
local NoteKinds = require("pbui/notes/notekinds")
local SelectionPopup = require("pbui/notes/selectionpopup")

local Selection = {}

local screenBoxes, selectionPage = Annotations.screenBoxes, Annotations.selectionPage

local function webSearch(text)
    if not (text and Device:canOpenLink()) then return end
    Device:openLink(
        "https://www.google.com/search?q=" .. util.urlEncode(util.cleanupSelectedText(text))
    )
end

-- KOReader's highlight menu items the popup does itself: the colours, comment, dictionary
local IN_POPUP = { ["02_highlight"] = true, ["04_add_note"] = true, ["06_dictionary"] = true }

--- ···: KOReader's highlight menu, its items from ReaderHighlight's own list (so other
--- plugins' are there too), shown as the firmware's popup menu over where the popup was.
--- For a highlight (index), as KOReader's highlight dialog does for its "…".
function Selection.moreMenu(hl, index, near)
    local choices = {}
    local function add(text, callback)
        table.insert(choices, { text = text, callback = callback })
    end
    if index then
        local item = hl.ui.annotation.annotations[index]
        hl.selected_text = util.tableDeepCopy(item)
        add(C_("Highlight", "Style"), function()
            hl:editHighlightStyle(index)
        end)
        add(_("Details"), function()
            hl.ui.bookmark:showBookmarkDetails(index)
        end)
    end
    for id, make in ffiUtil.orderedPairs(hl._highlight_buttons) do
        if not IN_POPUP[id] then
            local b = make(hl, index)
            local shown = not b.show_in_highlight_dialog_func or b.show_in_highlight_dialog_func()
            if shown and b.enabled ~= false and b.callback then add(b.text, b.callback) end
        end
    end
    local function done()
        if index then
            hl.selected_text = nil
        else
            hl:clear()
        end
    end
    if #choices == 0 then return done() end
    Choice:new({
        choices = choices,
        plain = true,
        center = near,
        on_cancel = done,
    }):show()
end

local function popup(hl, args)
    if hl.pbui_popup then hl.pbui_popup:close() end
    local hl_panel
    local p = SelectionPopup:new {
        boxes = args.boxes,
        existing = args.existing,
        deletable = args.deletable,
        has_note = args.has_note,
        colors = Annotations.COLORS,
        current_color = args.color,
        paint_color = function(name)
            return hl:getHighlightColor(name, nil, true)
        end,
        on_action = function(...)
            hl.pbui_popup = nil
            hl.pbui_last_panel = hl_panel
            args.on_action(...)
        end,
        on_dismiss = function()
            hl.pbui_popup = nil
            if args.on_dismiss then args.on_dismiss() end
        end,
        on_drag = args.on_drag,
        on_drop = args.on_drop,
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
    local boxes = screenBoxes(hl, sel.sboxes or sel.pboxes, selectionPage(sel))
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
        on_drag = function(p0, p1)
            local new, new_boxes = Annotations.textBetween(hl, p0, p1)
            if not new then return end
            hl.selected_text = new
            return new_boxes
        end,
        on_action = function(action, color)
            sel = hl.selected_text or sel
            if action == "color" then
                Annotations.saveSelection(hl, sel, { color = color })
            elseif action == "comment" then
                -- A comment and a colour: saved as a highlight with its note
                NoteDialogs.newComment(hl, sel, {
                    color = hl.view.highlight.saved_color,
                    on_cancel = function()
                        hl:clear()
                    end,
                })
            elseif action == "more" then
                Selection.moreMenu(hl, nil, hl.pbui_last_panel)
            elseif action == "web" then
                webSearch(sel.text)
                hl:clear()
            elseif action == "dictionary" then
                hl:lookupDict()
            end
        end,
        on_dismiss = function()
            hl:clear()
        end,
    })
end

--- The popup for a highlight
function Selection.showForHighlight(hl, index, original_dialog)
    local item = hl.ui.annotation.annotations[index]
    if not item then return end
    local boxes = Annotations.highlightBoxes(hl, index)
    if #boxes == 0 then return original_dialog(hl, index) end
    -- Dragging its handles moves its ends, in books KOReader lays out itself (in a PDF it
    -- only moves a highlight's ends word by word, with its highlight dialog's arrows)
    local on_drag, on_drop, drag
    if hl.ui.rolling then
        on_drag, on_drop, drag = Annotations.endsDrag(hl, item)
    end
    popup(hl, {
        boxes = boxes,
        existing = true,
        on_drag = on_drag,
        on_drop = on_drop,
        has_note = Annotations.hasComment(item),
        color = item.color,
        on_action = function(action, color)
            -- As the handles left it
            if drag then
                item = drag.item
                boxes = drag.boxes or boxes
            end
            index = Annotations.indexOf(hl, item) or index
            if action == "color" then
                Annotations.recolor(hl, item, color)
            elseif action == "comment" then
                NoteKinds.edit(hl, item)
            elseif action == "more" then
                Selection.moreMenu(hl, index, hl.pbui_last_panel)
            elseif action == "web" then
                webSearch(item.text)
            elseif action == "dictionary" then
                -- The panel's marker removes the highlight's dictionary note, if it is one
                hl.pbui_lookup_item = item
                hl.ui.dictionary:onLookupWord(util.cleanupSelectedText(item.text), false, boxes)
            elseif action == "delete" then
                -- The whole note, at once, as the firmware's bin: a screenshot's files too
                NoteKinds.delete(hl, item)
            end
        end,
    })
end

-- The marks for KOReader's current selection, while there's one and no popup draws them
local function currentMarks(hl)
    local sel = hl.selected_text
    if hl.pbui_popup or hl.pbui_dict or hl.select_mode or not (sel and hl.hold_pos) then return end
    local boxes = screenBoxes(hl, sel.sboxes or sel.pboxes, selectionPage(sel))
    if #boxes == 0 then return end
    return SelectionPopup.marks(boxes)
end

--- Where the current selection's marks are painted, or nil if they aren't: for whatever
--- takes the selection over to refresh, as the marks stand aside for it
function Selection.marksRegion(hl)
    local marks = currentMarks(hl)
    return marks and marks:marksRegion()
end

-- No grey fill: crengine's selection isn't drawn (except in Select mode), a PDF's isn't
-- painted, and the marks are painted with the page instead
local function replaceFill(ui, hl)
    local doc = ui.document
    if ui.rolling and doc then
        local get_word, get_text = doc.getWordFromPosition, doc.getTextFromPositions
        doc.getWordFromPosition = function(d, pos, no_draw)
            return get_word(d, pos, no_draw or not hl.select_mode)
        end
        doc.getTextFromPositions = function(d, p0, p1, no_draw)
            return get_text(d, p0, p1, no_draw or not hl.select_mode)
        end
    end
    local view = ui.view
    local draw_temp = view.drawTempHighlight
    view.drawTempHighlight = function(v, ...)
        if hl.select_mode then return draw_temp(v, ...) end
    end
    view:registerViewModule("pbui_selection_marks", {
        paintTo = function(_, bb)
            local marks = currentMarks(hl)
            if marks then marks:paintMarks(bb) end
        end,
    })
end

--- Hooks the reader's ReaderHighlight
function Selection.install(ui)
    local hl = ui.highlight
    if not hl or hl.pbui_selection then return end
    hl.pbui_selection = true
    replaceFill(ui, hl)
    -- The long press refreshes only the word's box: the handles hang below it
    local original_hold = hl.onHold
    hl.onHold = function(h, arg, ges)
        local res = original_hold(h, arg, ges)
        local marks = currentMarks(h)
        if marks then
            UIManager:setDirty(h.dialog, function()
                return "ui", marks:marksRegion()
            end)
        end
        return res
    end
    local original_menu = hl.onShowHighlightMenu
    local original_dialog = hl.showHighlightDialog
    local original_release = hl.onHoldRelease

    -- A selection's menu (KOReader's "ask" action), unless it's for extending a highlight
    hl.onShowHighlightMenu = function(h, index)
        if index or not h.selected_text then return original_menu(h, index) end
        Selection.showForSelection(h, original_menu)
        return true
    end

    -- A highlight's dialog, wherever KOReader opens it: its popup, note or not. Its note is
    -- reached from the popup's comment button (edit_comment when it has one), as the
    -- firmware's comment is (main.qml's onCreateComment), not from the text
    hl.showHighlightNoteOrDialog = function(h, index)
        return Selection.showForHighlight(h, index, original_dialog)
    end

    -- A tap on a highlight does nothing of its own, as the firmware's (user, 2026-12-03): it
    -- goes on to the page (a page turn, the menu). KOReader's chooser between overlapping
    -- highlights never shows. Its Select mode's taps are answered before this.
    hl.showChooseHighlightDialog = function()
        return false
    end

    hl.onHoldRelease = function(h, arg, ges)
        if not h.select_mode and h.is_word_selection and h.hold_pos and not h.clear_id then
            -- A long press on a highlight: that highlight's popup
            local index = Annotations.highlightAt(h, h.hold_pos)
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
