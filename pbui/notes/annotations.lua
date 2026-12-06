--[[--
Every change the plugin makes to a note, and where a note shows on the screen: through
KOReader's own calls (ReaderHighlight's saveHighlight and deleteHighlight, ReaderAnnotation's
AnnotationsModified), so KOReader keeps its chapter, page number, PDF annotation and counts
as it does for its own. Nothing here draws or asks anything: the popups, dialogs and lists
that use it are selection.lua, notedialogs.lua, noteicons.lua, notemode.lua (and its
camera and eraser), notes.lua and contents.lua; the notes of the plugin's own on top of a
highlight or bookmark are dictnote.lua's and snapnote.lua's, which change them through it.

What it leaves to others: which kind a note is and what each kind offers (notekinds.lua);
a screenshot note's forms and files (snapnote.lua, snapfiles.lua); a dictionary note's
parts (dictnote.lua). Every change ends in Annotations.redrawPage, the page drawn again, so
no caller redraws after one.

`hl` is the reader's ReaderHighlight, `item` an entry of ui.annotation.annotations (its
position there changes as notes are added and moved: indexOf finds it again).
]]

local Event = require("ui/event")
local UIManager = require("ui/uimanager")

local Annotations = {}

-- The firmware's four marker colours (blue, pink, yellow, green on a colour screen), by
-- KOReader's names for its nearest colours: the selection popup's, the comment dialog's,
-- note mode's colour popup and the notes filter's
Annotations.COLORS = { "blue", "purple", "yellow", "green" }

-- The plugin's own fields on a note, kept when KOReader saves it again (moveHighlight):
-- a dictionary note's parts (dictnote.lua), a screenshot note's screenshot (snapnote.lua)
Annotations.PLUGIN_FIELDS = { "pbui_dict", "pbui_snapshot" }

-- Called as fn(hl, old, new) once moveHighlight has saved a highlight again at new ends,
-- its plugin fields carried over: what keeps its own record of the ends follows them
-- (snapnote.lua: a screenshot's anchor word)
Annotations.MOVED_HOOKS = {}

--- Whether a note has a comment: a note with something other than spaces (KOReader's own
--- note editor may leave one blank; setComment never does). Not the same as
--- NoteKinds.hasContent, which counts a dictionary note's parts and a screenshot too.
function Annotations.hasComment(item)
    return item ~= nil and item.note ~= nil and item.note:match("%S") ~= nil
end

--- Where a note is now in KOReader's list, or nil if it's gone
function Annotations.indexOf(highlight, item)
    for i, a in ipairs(highlight.ui.annotation.annotations) do
        if a == item then return i end
    end
end

--- Deletes a note, highlight and all, as KOReader's own delete does
function Annotations.delete(highlight, item)
    local index = Annotations.indexOf(highlight, item)
    if index then highlight:deleteHighlight(index) end
end

-- Where on the screen ------------------------------------------------------------------------

--- Boxes on a page (page: in a paged document; nil in a flowing one) to the screen, those
--- in sight
function Annotations.screenBoxes(highlight, boxes, page)
    local out = {}
    for _index, box in ipairs(boxes or {}) do
        local r = highlight.view:pageToScreenTransform(page, box)
        if r then table.insert(out, r) end
    end
    return out
end

--- The page a selection is on, in a paged document (pos0 a table); nil in a flowing one
function Annotations.selectionPage(sel)
    return sel.pos0 and type(sel.pos0) == "table" and sel.pos0.page or nil
end

--- A note's highlight boxes on the screen, from those KOReader last drew
function Annotations.highlightBoxes(highlight, index)
    local item = highlight.ui.annotation.annotations[index]
    if not item then return {} end
    local page = highlight.ui.paging and item.pos0.page or nil
    return Annotations.screenBoxes(highlight, highlight:getHighlightVisibleBoxes(index), page)
end

local function inside(pos, box)
    return pos.x >= box.x and pos.x < box.x + box.w and pos.y >= box.y and pos.y < box.y + box.h
end

--- The index of the highlight under a point on the page as KOReader draws it, if any.
--- Where notes overlap (a comment and a dictionary note on one word), a plain mark or a
--- comment comes before one of the plugin's own notes (a dictionary note, a screenshot's
--- word), so the popup and the mark's menu act on the mark seen (user, 2026-12-03; the
--- firmware takes any one).
function Annotations.highlightAt(highlight, page_pos)
    local list = highlight.ui.annotation.annotations
    local first
    for _index, box in ipairs(highlight.view.highlight.visible_boxes or {}) do
        if inside(page_pos, box.rect) then
            local item = list[box.index]
            if item and not item.pbui_dict and not item.pbui_snapshot then return box.index end
            first = first or box.index
        end
    end
    return first
end

--- The index of the highlight under a point on the screen, if any
function Annotations.highlightAtScreen(highlight, pos)
    local page_pos = highlight.view:screenToPageTransform(pos)
    return page_pos and Annotations.highlightAt(highlight, page_pos)
end

--- Every highlight under a path on the screen (a tap is one point, a drag its points in
--- order), each once, in the order the path reaches them. Between two points the path is
--- followed in steps no longer than STEP, so a quick drag doesn't jump a short mark.
local STEP = 4
function Annotations.highlightsAt(highlight, points)
    local items, seen = {}, {}
    local list = highlight.ui.annotation.annotations
    local function collectAt(x, y)
        local page_pos = highlight.view:screenToPageTransform { x = x, y = y }
        if not page_pos then return end
        for _index, box in ipairs(highlight.view.highlight.visible_boxes or {}) do
            local item = list[box.index]
            if item and not seen[item] and inside(page_pos, box.rect) then
                seen[item] = true
                table.insert(items, item)
            end
        end
    end
    for i, point in ipairs(points) do
        local prev = points[i - 1]
        if prev then
            local dx, dy = point.x - prev.x, point.y - prev.y
            local steps = math.ceil(math.max(math.abs(dx), math.abs(dy)) / STEP)
            for k = 1, steps - 1 do
                collectAt(prev.x + dx * k / steps, prev.y + dy * k / steps)
            end
        end
        collectAt(point.x, point.y)
    end
    return items
end

--- The text between two points on the screen, as KOReader's own selection gives it, and its
--- boxes on the screen; nil if there's none there (or, in a PDF, they're on different pages)
function Annotations.textBetween(highlight, from_pos, to_pos)
    local doc = highlight.ui.document
    local sel, page
    if highlight.ui.rolling then
        -- Not drawn: the selection is shown by the popup's marks
        sel = doc:getTextFromPositions(from_pos, to_pos, true)
    else
        local page_from, page_to =
            highlight.view:screenToPageTransform(from_pos),
            highlight.view:screenToPageTransform(to_pos)
        if not (page_from and page_to) or page_from.page ~= page_to.page then return end
        sel = doc:getTextFromPositions(page_from, page_to)
        page = page_from.page
    end
    if not (sel and sel.pos0 and sel.pos1 and sel.text and sel.text ~= "") then return end
    local boxes = Annotations.screenBoxes(highlight, sel.sboxes or sel.pboxes, page)
    if #boxes == 0 then return end
    return sel, boxes
end

-- Changes ---------------------------------------------------------------------------------

--- A page bookmark renamed (the Bookmarks tab's Rename): its text, marked edited as
--- KOReader marks a bookmark's text a reader has changed (snapnote.lua renames a screenshot)
function Annotations.renameBookmark(ui, item, text)
    item.text = text
    item.text_edited = true
    ui.annotation:onAnnotationsModified { item }
end

--- A note changed: the page drawn again (its marks, its margin icons). Every change here
--- ends in it, as do snapnote.lua's (but a new or retaken screenshot's, which note mode
--- refreshes itself, only where the area was) and so dictnote.lua's; KOReader's own
--- deleteHighlight draws the page again itself. Callers don't redraw the page after them.
function Annotations.redrawPage(highlight)
    UIManager:setDirty(highlight.dialog, "ui")
end

--- Remembers color as the marker's: KOReader's saved_color, and its setting
function Annotations.rememberColor(highlight, color)
    highlight.view.highlight.saved_color = color
    G_reader_settings:saveSetting("highlight_color", color)
end

--- A note's comment set (nil or blank: removed), as ReaderBookmark:setBookmarkNote's Save:
--- a highlight that gains or loses its comment is counted as KOReader counts it
function Annotations.setComment(highlight, item, text)
    local ui = highlight.ui
    if text and not text:match("%S") then text = nil end
    local before = ui.bookmark.getBookmarkType(item)
    item.note = text
    highlight:writePdfAnnotation("content", item, text or "")
    local after = ui.bookmark.getBookmarkType(item)
    if before ~= after then
        local gained = before == "highlight"
        ui:handleEvent(Event:new("AnnotationsModified", {
            item,
            nb_highlights_added = gained and -1 or 1,
            nb_notes_added = gained and 1 or -1,
        }))
    else
        ui.annotation:onAnnotationsModified { item }
    end
    Annotations.redrawPage(highlight)
end

--- A note's colour changed, as ReaderHighlight:editHighlightColor
function Annotations.recolor(highlight, item, color)
    if item.color == color then return end
    highlight:writePdfAnnotation("delete", item)
    item.color = color
    if highlight.ui.paging then
        highlight:writePdfAnnotation("save", item)
        if item.note then highlight:writePdfAnnotation("content", item, item.note) end
    end
    Annotations.redrawPage(highlight)
    highlight.ui:handleEvent(Event:new("AnnotationsModified", { item }))
end

--- A highlight's comment, as the comment dialog saves it (notedialogs.lua, through the
--- note's kind): its note with its colour, the highlight staying without it. Each returns
--- the note as it then is (snapnote.lua's COMMENT changes a screenshot note's form).
Annotations.COMMENT = {
    save = function(highlight, item, text, color)
        Annotations.recolor(highlight, item, color)
        Annotations.setComment(highlight, item, text)
        return item
    end,
    remove = function(highlight, item)
        Annotations.setComment(highlight, item, nil)
        return item
    end,
    -- The text it's on, as the dialog shows it
    quote = function(item)
        return item.text
    end,
}

--- A note's words made KOReader's selection again (not drawn), for a second note over
--- them (saveSelection); returns it
function Annotations.selectAgain(highlight, item)
    highlight.selected_text =
        { text = item.text, pos0 = item.pos0, pos1 = item.pos1, pboxes = item.pboxes }
    return highlight.selected_text
end

--- Saves KOReader's selection sel as a highlight; returns it. args:
--- - color: its colour, remembered as the marker's (nil: KOReader's saved one, as it is);
--- - note: its comment;
--- - extend: false to keep it as selected (KOReader's default extends it to the sentence's
---   punctuation, as its own Highlight button does);
--- - fields: the plugin's own fields to set on it;
--- - keep: true to keep the selection (the dictionary panel stays open on it).
function Annotations.saveSelection(highlight, sel, args)
    args = args or {}
    local note = args.note
    if note ~= nil then sel.note = note end
    if args.color then
        sel.color = args.color
        Annotations.rememberColor(highlight, args.color)
    end
    local index = highlight:saveHighlight(args.extend ~= false)
    local item = index and highlight.ui.annotation.annotations[index]
    -- Shim: the device's KOReader (v2026.07.2) extends the selection to the sentence's
    -- punctuation by putting a new one in its place, which hasn't the note, so the
    -- highlight was saved without it; newer KOReader extends it in place. The note is set
    -- on the saved highlight as an edit sets it. Not needed once the device runs a
    -- KOReader whose saveHighlight keeps selected_text's fields.
    if item and note and note:match("%S") and item.note ~= note then
        Annotations.setComment(highlight, item, note)
    end
    if item then
        for k, v in pairs(args.fields or {}) do
            item[k] = v
        end
    end
    if not args.keep then highlight:clear() end
    Annotations.redrawPage(highlight)
    return item
end

--- A highlight moved to a new selection's ends, as KOReader's own Select mode extends one
--- (ReaderHighlight:extendSelection, then saveHighlight): deleted and saved again over the
--- new ends, keeping its date, style, colour and note, so KOReader fills in the rest as it
--- does for its own (chapter, epubcfi, PDF annotation, events), and the plugin's own fields
--- (PLUGIN_FIELDS). Returns the highlight as saved, a new item in KOReader's list.
function Annotations.moveHighlight(highlight, item, sel)
    local index = Annotations.indexOf(highlight, item)
    if not index then return item end
    highlight:deleteHighlight(index)
    highlight.selected_text = {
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
    local new_index = highlight:saveHighlight()
    highlight.selected_text = nil
    local new = new_index and highlight.ui.annotation.annotations[new_index]
    if not new then return item end
    for _index, k in ipairs(Annotations.PLUGIN_FIELDS) do
        new[k] = item[k]
    end
    for _index, hook in ipairs(Annotations.MOVED_HOOKS) do
        hook(highlight, item, new)
    end
    Annotations.redrawPage(highlight)
    return new
end

--- Dragging a highlight's ends (the popup's handles, Edit borders): an on_drag for the
--- handles, taking screen points (to_page maps them, for note mode's smaller page) to the
--- text between them and its boxes; an on_drop that moves the highlight there. state.item
--- is the highlight as it is after a drop, state.boxes the last boxes on the screen.
function Annotations.endsDrag(highlight, item, to_page)
    to_page = to_page or function(p)
        return p
    end
    local state = { item = item }
    local pending
    local function on_drag(from_pos, to_pos)
        local new, boxes = Annotations.textBetween(highlight, to_page(from_pos), to_page(to_pos))
        if not new then return end
        pending = new
        state.boxes = boxes
        return boxes
    end
    local function on_drop()
        if not pending then return end
        state.item = Annotations.moveHighlight(highlight, state.item, pending)
        pending = nil
    end
    return on_drag, on_drop, state
end

return Annotations
