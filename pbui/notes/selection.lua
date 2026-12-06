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
local Patch = require("pbui/base/patch")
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
local function moreMenu(highlight, index, near)
    local choices = {}
    local function add(text, callback)
        table.insert(choices, { text = text, callback = callback })
    end
    if index then
        local item = highlight.ui.annotation.annotations[index]
        highlight.selected_text = util.tableDeepCopy(item)
        add(C_("Highlight", "Style"), function()
            highlight:editHighlightStyle(index)
        end)
        add(_("Details"), function()
            highlight.ui.bookmark:showBookmarkDetails(index)
        end)
    end
    for id, make in ffiUtil.orderedPairs(highlight._highlight_buttons) do
        if not IN_POPUP[id] then
            local b = make(highlight, index)
            local shown = not b.show_in_highlight_dialog_func or b.show_in_highlight_dialog_func()
            if shown and b.enabled ~= false and b.callback then add(b.text, b.callback) end
        end
    end
    local function done()
        if index then
            highlight.selected_text = nil
        else
            highlight:clear()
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

local function popup(highlight, args)
    local state = highlight.ui.pbui.state
    if state.popup then state.popup:close() end
    local hl_panel
    local selection_popup = SelectionPopup:new {
        boxes = args.boxes,
        existing = args.existing,
        deletable = args.deletable,
        has_note = args.has_note,
        colors = Annotations.COLORS,
        current_color = args.color,
        paint_color = function(name)
            return highlight:getHighlightColor(name, nil, true)
        end,
        on_action = function(...)
            state.popup = nil
            state.last_panel = hl_panel
            args.on_action(...)
        end,
        on_dismiss = function()
            state.popup = nil
            if args.on_dismiss then args.on_dismiss() end
        end,
        on_drag = args.on_drag,
        on_drop = args.on_drop,
    }
    hl_panel = selection_popup.panel
    state.popup = selection_popup
    selection_popup:show()
    return selection_popup
end

--- The popup for the current selection
local function showForSelection(highlight, show_menu)
    local sel = highlight.selected_text
    if not sel then return end
    local boxes = screenBoxes(highlight, sel.sboxes or sel.pboxes, selectionPage(sel))
    if #boxes == 0 then return show_menu(highlight) end
    -- No fill on the selection: only the popup's marks show it
    if highlight.ui.rolling then
        highlight.ui.document:clearSelection()
    else
        highlight.view.highlight.temp = {}
    end
    UIManager:setDirty(highlight.dialog, "ui")
    popup(highlight, {
        boxes = boxes,
        color = highlight.view.highlight.saved_color,
        on_drag = function(p0, p1)
            local new, new_boxes = Annotations.textBetween(highlight, p0, p1)
            if not new then return end
            highlight.selected_text = new
            return new_boxes
        end,
        on_action = function(action, color)
            sel = highlight.selected_text or sel
            if action == "color" then
                Annotations.saveSelection(highlight, sel, { color = color })
            elseif action == "comment" then
                -- A comment and a colour: saved as a highlight with its note
                NoteDialogs.newComment(highlight, sel, {
                    color = highlight.view.highlight.saved_color,
                    on_cancel = function()
                        highlight:clear()
                    end,
                })
            elseif action == "more" then
                moreMenu(highlight, nil, highlight.ui.pbui.state.last_panel)
            elseif action == "web" then
                webSearch(sel.text)
                highlight:clear()
            elseif action == "dictionary" then
                highlight:lookupDict()
            end
        end,
        on_dismiss = function()
            highlight:clear()
        end,
    })
end

--- The popup for a highlight
local function showForHighlight(highlight, index, show_dialog)
    local item = highlight.ui.annotation.annotations[index]
    if not item then return end
    local boxes = Annotations.highlightBoxes(highlight, index)
    if #boxes == 0 then return show_dialog(highlight, index) end
    -- Dragging its handles moves its ends, in books KOReader lays out itself (in a PDF it
    -- only moves a highlight's ends word by word, with its highlight dialog's arrows)
    local on_drag, on_drop, drag
    if highlight.ui.rolling then
        on_drag, on_drop, drag = Annotations.endsDrag(highlight, item)
    end
    popup(highlight, {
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
            index = Annotations.indexOf(highlight, item) or index
            if action == "color" then
                Annotations.recolor(highlight, item, color)
            elseif action == "comment" then
                NoteKinds.edit(highlight, item)
            elseif action == "more" then
                moreMenu(highlight, index, highlight.ui.pbui.state.last_panel)
            elseif action == "web" then
                webSearch(item.text)
            elseif action == "dictionary" then
                -- The panel's marker removes the highlight's dictionary note, if it is one
                highlight.ui.pbui.state.lookup_item = item
                highlight.ui.dictionary:onLookupWord(
                    util.cleanupSelectedText(item.text),
                    false,
                    boxes
                )
            elseif action == "delete" then
                -- The whole note, at once, as the firmware's bin: a screenshot's files too
                NoteKinds.delete(highlight, item)
            end
        end,
    })
end

-- The marks for KOReader's current selection, while there's one and no popup draws them
local function currentMarks(highlight)
    local sel = highlight.selected_text
    if
        highlight.ui.pbui.state.popup
        or highlight.ui.pbui.state.dict
        or highlight.select_mode
        or not (sel and highlight.hold_pos)
    then
        return
    end
    local boxes = screenBoxes(highlight, sel.sboxes or sel.pboxes, selectionPage(sel))
    if #boxes == 0 then return end
    return SelectionPopup.marks(boxes)
end

--- Where the current selection's marks are painted, or nil if they aren't: for whatever
--- takes the selection over to refresh, as the marks stand aside for it
function Selection.marksRegion(highlight)
    local marks = currentMarks(highlight)
    return marks and marks:marksRegion()
end

-- No grey fill: crengine's selection isn't drawn (except in Select mode), a PDF's isn't
-- painted, and the marks are painted with the page instead
local function replaceFill(ui, highlight)
    local doc = ui.document
    if ui.rolling and doc then
        Patch.wrap(doc, "getWordFromPosition", function(original, d, pos, no_draw)
            return original(d, pos, no_draw or not highlight.select_mode)
        end)
        Patch.wrap(doc, "getTextFromPositions", function(original, d, p0, p1, no_draw)
            return original(d, p0, p1, no_draw or not highlight.select_mode)
        end)
    end
    local view = ui.view
    Patch.wrap(view, "drawTempHighlight", function(original, v, ...)
        if highlight.select_mode then return original(v, ...) end
    end)
    view:registerViewModule("pbui_selection_marks", {
        paintTo = function(_self, bb)
            local marks = currentMarks(highlight)
            if marks then marks:paintMarks(bb) end
        end,
    })
end

--- Hooks the reader's ReaderHighlight
function Selection.install(ui)
    local highlight = ui.highlight
    if not highlight then return end
    replaceFill(ui, highlight)
    -- The long press refreshes only the word's box: the handles hang below it
    Patch.wrap(highlight, "onHold", function(original, h, arg, ges)
        local res = original(h, arg, ges)
        local marks = currentMarks(h)
        if marks then
            UIManager:setDirty(h.dialog, function()
                return "ui", marks:marksRegion()
            end)
        end
        return res
    end)
    local show_dialog = highlight.showHighlightDialog

    -- A selection's menu (KOReader's "ask" action), unless it's for extending a highlight
    Patch.wrap(highlight, "onShowHighlightMenu", function(original, h, index)
        if index or not h.selected_text then return original(h, index) end
        showForSelection(h, original)
        return true
    end)

    -- A highlight's dialog, wherever KOReader opens it: its popup, note or not. Its note is
    -- reached from the popup's comment button (edit_comment when it has one), as the
    -- firmware's comment is (main.qml's onCreateComment), not from the text
    Patch.replace(highlight, "showHighlightNoteOrDialog", function(h, index)
        return showForHighlight(h, index, show_dialog)
    end)

    -- A tap on a highlight does nothing of its own, as the firmware's (user, 2026-12-03): it
    -- goes on to the page (a page turn, the menu). KOReader's chooser between overlapping
    -- highlights never shows. Its Select mode's taps are answered before this.
    Patch.replace(highlight, "showChooseHighlightDialog", function()
        return false
    end)

    Patch.wrap(highlight, "onHoldRelease", function(original, h, arg, ges)
        if not h.select_mode and h.is_word_selection and h.hold_pos and not h.clear_id then
            -- A long press on a highlight: that highlight's popup
            local index = Annotations.highlightAt(h, h.hold_pos)
            if index then
                h:_resetHoldTimer(true)
                h:clear()
                showForHighlight(h, index, show_dialog)
                return true
            end
            -- A long press on a word: the popup, not the dictionary
            h.is_word_selection = false
        end
        return original(h, arg, ges)
    end)
end

return Selection
