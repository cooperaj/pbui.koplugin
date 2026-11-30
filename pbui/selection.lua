--[[--
Selecting text as the firmware's reader does: a long press on a word, or a selection
dragged out, opens the selection popup (selectionpopup.lua), never KOReader's dialog or
straight to the dictionary; a long press or tap on a highlight opens it for that highlight,
with a bin, whether or not it has a note.

A selection is marked only by the firmware's bar and handles, from the moment the long
press selects a word: KOReader's grey fill is never drawn (crengine is asked not to draw its
selection, and a PDF's selection boxes aren't painted), and the marks are drawn with the page
(a view module) while KOReader holds a selection, then by the popup while it's open. Only
KOReader's own Select mode, for selections across pages, keeps its fill.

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
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local util = require("util")
local _ = require("gettext")
local C_ = _.pgettext

local Choice = require("pbui/choice")
local CommentDialog = require("pbui/commentdialog")
local SelectionPopup = require("pbui/selectionpopup")

local Selection = {}

-- The firmware's four marker colours (blue, pink, yellow, green on a colour screen), by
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

--- The highlight under a point on the screen, if any
function Selection.highlightAtScreen(hl, pos)
    local page_pos = hl.view:screenToPageTransform(pos)
    return page_pos and highlightAt(hl, page_pos)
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
        center = near,
        on_choose = function(i) actions[i]() end,
        on_cancel = done,
    }:show()
end

-- The text between two points on the screen, as KOReader's own selection gives it, and its
-- boxes on the screen; nil if there's none there (or, in a PDF, they're on different pages)
function Selection.textBetween(hl, p0, p1)
    local doc = hl.ui.document
    local sel, page
    if hl.ui.rolling then
        -- Not drawn: the selection is shown by the popup's marks
        sel = doc:getTextFromPositions(p0, p1, true)
    else
        local q0, q1 = hl.view:screenToPageTransform(p0), hl.view:screenToPageTransform(p1)
        if not (q0 and q1) or q0.page ~= q1.page then return end
        sel = doc:getTextFromPositions(q0, q1)
        page = q0.page
    end
    if not (sel and sel.pos0 and sel.pos1 and sel.text and sel.text ~= "") then return end
    local boxes = screenBoxes(hl, sel.sboxes or sel.pboxes, page)
    if #boxes == 0 then return end
    return sel, boxes
end

--- Where a highlight is now in the list (which changes as highlights are added or moved)
function Selection.indexOf(hl, item)
    for i, a in ipairs(hl.ui.annotation.annotations) do
        if a == item then return i end
    end
end
local indexOf = Selection.indexOf

--- A highlight's boxes on the screen
function Selection.highlightBoxes(hl, index)
    local item = hl.ui.annotation.annotations[index]
    if not item then return {} end
    local page = hl.ui.paging and item.pos0.page or nil
    return screenBoxes(hl, hl:getHighlightVisibleBoxes(index), page)
end

-- The highlight's colour changed, as ReaderHighlight:editHighlightColor
local function recolor(hl, item, color)
    if item.color == color then return end
    hl:writePdfAnnotation("delete", item)
    item.color = color
    if hl.ui.paging then
        hl:writePdfAnnotation("save", item)
        if item.note then hl:writePdfAnnotation("content", item, item.note) end
    end
    UIManager:setDirty(hl.dialog, "ui")
    hl.ui:handleEvent(Event:new("AnnotationsModified", { item }))
end

--- Remembers color as the marker's: KOReader's saved_color, and its setting.
function Selection.rememberColor(hl, color)
    hl.view.highlight.saved_color = color
    G_reader_settings:saveSetting("highlight_color", color)
end

--- Saves KOReader's selection sel as a highlight in color (remembered as the marker's),
--- with note if given, and clears the selection.
function Selection.saveSelection(hl, sel, color, note)
    if note ~= nil then sel.note = note end
    sel.color = color
    Selection.rememberColor(hl, color)
    local index = hl:saveHighlight(true)
    -- Shim: the device's KOReader (v2026.07.2) extends the selection to the sentence's
    -- punctuation by putting a new one in its place, which hasn't the note, so the
    -- highlight was saved without it; newer KOReader extends it in place. The note is set
    -- on the saved highlight as an edit sets it. Not needed once the device runs a
    -- KOReader whose saveHighlight keeps selected_text's fields.
    local item = index and hl.ui.annotation.annotations[index]
    if item and note and note:match("%S") and item.note ~= note then
        Selection.setNote(hl, item, note)
    end
    hl:clear()
end

-- The page a selection is on, in a paged document (pos0 a table); nil in a flowing one
local function selectionPage(sel)
    return sel.pos0 and type(sel.pos0) == "table" and sel.pos0.page or nil
end

-- A highlight's note set (nil: removed), as ReaderBookmark:setBookmarkNote's Save
function Selection.setNote(hl, item, text)
    local ui = hl.ui
    if text and not text:match("%S") then text = nil end
    local before = ui.bookmark.getBookmarkType(item)
    item.note = text
    hl:writePdfAnnotation("content", item, text or "")
    local after = ui.bookmark.getBookmarkType(item)
    if before ~= after then
        if before == "highlight" then
            ui:handleEvent(Event:new("AnnotationsModified", { item, nb_highlights_added = -1, nb_notes_added = 1 }))
        else
            ui:handleEvent(Event:new("AnnotationsModified", { item, nb_highlights_added = 1, nb_notes_added = -1 }))
        end
    else
        ui.annotation:onAnnotationsModified({ item })
    end
    UIManager:setDirty(hl.dialog, "ui")
end

--- A highlight moved to a new selection's ends, as KOReader's own Select mode extends one
--- (ReaderHighlight:extendSelection, then saveHighlight): the highlight deleted and saved
--- again over the new ends, keeping its date, style, colour and note, so KOReader fills
--- in the rest as it does for its own (chapter, epubcfi, PDF annotation, events). The
--- plugin's own fields on it (a dictionary note's pbui_dict) come across too. Returns the
--- highlight as saved, a new item in KOReader's list.
function Selection.moveHighlight(hl, item, sel)
    local index = indexOf(hl, item)
    if not index then return item end
    hl:deleteHighlight(index)
    hl.selected_text = {
        is_extended = true,
        datetime = item.datetime,
        drawer = item.drawer,
        color = item.color,
        note = item.note,
        text = sel.text,
        pos0 = sel.pos0,
        pos1 = sel.pos1,
        pboxes = sel.pboxes,
    }
    local new_index = hl:saveHighlight()
    hl.selected_text = nil
    local new = new_index and hl.ui.annotation.annotations[new_index]
    if not new then return item end
    new.pbui_dict = item.pbui_dict
    UIManager:setDirty(hl.dialog, "ui")
    return new
end

-- The firmware's comment dialog (commentdialog.lua), for a highlight or a new selection
function Selection.commentDialog(hl, args)
    CommentDialog:new{
        text = args.text,
        editing = args.text ~= nil and args.text ~= "",
        colors = Selection.COLORS,
        color = args.color,
        paint_color = function(name) return hl:getHighlightColor(name, nil, true) end,
        highlighted_text = args.highlighted_text,
        on_save = args.on_save,
        on_delete = args.on_delete,
        on_cancel = args.on_cancel,
        viewing = args.viewing,
        on_edit = args.on_edit,
        title_text = args.title_text,
    }:show()
end

--- The comment dialog for a highlight: its comment and colour saved, or its comment removed
--- (the highlight stays)
function Selection.editComment(hl, item)
    local Dictionary = require("pbui/dictionary")
    if Dictionary.isNote(item) then
        -- A dictionary note's translation alone: the firmware's EditSavedTranslation
        local text = Dictionary.translationText(item)
        return Selection.commentDialog(hl, {
            title_text = _("Edit saved translation"),
            text = text,
            highlighted_text = item.text,
            on_save = function(new) Dictionary.setTranslation(hl, item, new) end,
            on_delete = function() Dictionary.setTranslation(hl, item, nil) end,
        })
    end
    Selection.commentDialog(hl, {
        text = item.note,
        highlighted_text = item.text,
        color = item.color,
        on_save = function(text, chosen)
            recolor(hl, item, chosen)
            Selection.setNote(hl, item, text)
        end,
        on_delete = function() Selection.setNote(hl, item, nil) end,
    })
end

--- A dictionary note's context edited (the firmware's EditContext): DELETE removes it
function Selection.editContext(hl, item)
    local Dictionary = require("pbui/dictionary")
    Selection.commentDialog(hl, {
        title_text = _("Edit context"),
        text = Dictionary.contextText(item),
        highlighted_text = item.text,
        on_save = function(text) Dictionary.setContext(hl, item, text) end,
        on_delete = function() Dictionary.setContext(hl, item, nil) end,
    })
end

--- A note's comment shown, as its margin icon's tap shows it (noteicons.lua): the comment
--- dialog's View state; for a dictionary note ViewTranslation, its translation alone.
--- DELETE removes the comment (the highlight stays), or the translation (the rest stays a
--- dictionary note, as the firmware's); EDIT edits it.
function Selection.viewComment(hl, item)
    local Dictionary = require("pbui/dictionary")
    if Dictionary.isNote(item) then
        return Selection.commentDialog(hl, {
            viewing = "translation",
            text = Dictionary.translationText(item),
            on_delete = function() Dictionary.setTranslation(hl, item, nil) end,
            on_edit = function() Selection.editComment(hl, item) end,
        })
    end
    Selection.commentDialog(hl, {
        viewing = "comment",
        text = item.note or "",
        on_delete = function() Selection.setNote(hl, item, nil) end,
        on_edit = function() Selection.editComment(hl, item) end,
    })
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
            local new, new_boxes = Selection.textBetween(hl, p0, p1)
            if not new then return end
            hl.selected_text = new
            return new_boxes
        end,
        on_action = function(action, color)
            sel = hl.selected_text or sel
            if action == "color" then
                Selection.saveSelection(hl, sel, color)
            elseif action == "comment" then
                -- A comment and a colour: saved as a highlight with its note
                Selection.commentDialog(hl, {
                    color = hl.view.highlight.saved_color,
                    highlighted_text = sel.text,
                    on_save = function(text, chosen) Selection.saveSelection(hl, sel, chosen, text) end,
                    on_cancel = function() hl:clear() end,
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
    -- Dragging its handles moves its ends, in books KOReader lays out itself (in a PDF it
    -- only moves a highlight's ends word by word, with its highlight dialog's arrows)
    local pending
    local on_drag, on_drop
    if hl.ui.rolling then
        on_drag = function(p0, p1)
            local new, new_boxes = Selection.textBetween(hl, p0, p1)
            if not new then return end
            pending = new
            boxes = new_boxes
            return new_boxes
        end
        on_drop = function()
            if not pending then return end
            item = Selection.moveHighlight(hl, item, pending)
            pending = nil
        end
    end
    popup(hl, {
        boxes = boxes,
        existing = true,
        on_drag = on_drag,
        on_drop = on_drop,
        has_note = item.note ~= nil and item.note ~= "",
        color = item.color,
        on_action = function(action, color)
            index = indexOf(hl, item) or index
            if action == "color" then
                recolor(hl, item, color)
            elseif action == "comment" then
                Selection.editComment(hl, item)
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
            UIManager:setDirty(h.dialog, function() return "ui", marks:marksRegion() end)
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

    -- A tap on a highlight: its popup, note or not, as the firmware's. Its note is reached
    -- from the popup's comment button (edit_comment when it has one), as the firmware's
    -- comment is (main.qml's onCreateComment), not from the text
    hl.showHighlightNoteOrDialog = function(h, index)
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
