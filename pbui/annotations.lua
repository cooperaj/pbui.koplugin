--[[--
Every change the plugin makes to a note, and where a note shows on the screen: through
KOReader's own calls (ReaderHighlight's saveHighlight and deleteHighlight, ReaderAnnotation's
AnnotationsModified), so KOReader keeps its chapter, page number, PDF annotation and counts
as it does for its own. Nothing here draws or asks anything: the popups and dialogs that
use it are selection.lua, notedialogs.lua, noteicons.lua, notemode.lua and notes.lua.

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

--- Where a note is now in KOReader's list, or nil if it's gone
function Annotations.indexOf(hl, item)
    for i, a in ipairs(hl.ui.annotation.annotations) do
        if a == item then return i end
    end
end

--- Deletes a note, highlight and all, as KOReader's own delete does
function Annotations.delete(hl, item)
    local index = Annotations.indexOf(hl, item)
    if index then hl:deleteHighlight(index) end
end

-- Where on the screen ------------------------------------------------------------------------

--- Boxes on a page (page: in a paged document; nil in a flowing one) to the screen, those
--- in sight
function Annotations.screenBoxes(hl, boxes, page)
    local out = {}
    for _, box in ipairs(boxes or {}) do
        local r = hl.view:pageToScreenTransform(page, box)
        if r then table.insert(out, r) end
    end
    return out
end

--- The page a selection is on, in a paged document (pos0 a table); nil in a flowing one
function Annotations.selectionPage(sel)
    return sel.pos0 and type(sel.pos0) == "table" and sel.pos0.page or nil
end

--- A note's highlight boxes on the screen, from those KOReader last drew
function Annotations.highlightBoxes(hl, index)
    local item = hl.ui.annotation.annotations[index]
    if not item then return {} end
    local page = hl.ui.paging and item.pos0.page or nil
    return Annotations.screenBoxes(hl, hl:getHighlightVisibleBoxes(index), page)
end

local function inside(pos, box)
    return pos.x >= box.x and pos.x < box.x + box.w and pos.y >= box.y and pos.y < box.y + box.h
end

--- The index of the highlight under a point on the page as KOReader draws it, if any.
--- Where notes overlap (a comment and a dictionary note on one word), a plain mark or a
--- comment comes before one of the plugin's own notes (a dictionary note, a screenshot's
--- word), so the popup and the mark's menu act on the mark seen (user, 2026-12-03; the
--- firmware takes any one).
function Annotations.highlightAt(hl, page_pos)
    local list = hl.ui.annotation.annotations
    local first
    for _, box in ipairs(hl.view.highlight.visible_boxes or {}) do
        if inside(page_pos, box.rect) then
            local item = list[box.index]
            if item and not item.pbui_dict and not item.pbui_snapshot then return box.index end
            first = first or box.index
        end
    end
    return first
end

--- The index of the highlight under a point on the screen, if any
function Annotations.highlightAtScreen(hl, pos)
    local page_pos = hl.view:screenToPageTransform(pos)
    return page_pos and Annotations.highlightAt(hl, page_pos)
end

--- Every highlight under a path on the screen (a tap is one point, a drag its points in
--- order), each once, in the order the path reaches them. Between two points the path is
--- followed in steps no longer than STEP, so a quick drag doesn't jump a short mark.
local STEP = 4
function Annotations.highlightsAt(hl, points)
    local items, seen = {}, {}
    local list = hl.ui.annotation.annotations
    local function at(x, y)
        local page_pos = hl.view:screenToPageTransform({ x = x, y = y })
        if not page_pos then return end
        for _, box in ipairs(hl.view.highlight.visible_boxes or {}) do
            local item = list[box.index]
            if item and not seen[item] and inside(page_pos, box.rect) then
                seen[item] = true
                table.insert(items, item)
            end
        end
    end
    for i, p in ipairs(points) do
        local prev = points[i - 1]
        if prev then
            local dx, dy = p.x - prev.x, p.y - prev.y
            local n = math.ceil(math.max(math.abs(dx), math.abs(dy)) / STEP)
            for k = 1, n - 1 do at(prev.x + dx * k / n, prev.y + dy * k / n) end
        end
        at(p.x, p.y)
    end
    return items
end

--- The text between two points on the screen, as KOReader's own selection gives it, and its
--- boxes on the screen; nil if there's none there (or, in a PDF, they're on different pages)
function Annotations.textBetween(hl, p0, p1)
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
    local boxes = Annotations.screenBoxes(hl, sel.sboxes or sel.pboxes, page)
    if #boxes == 0 then return end
    return sel, boxes
end

-- Changes ---------------------------------------------------------------------------------

--- Remembers color as the marker's: KOReader's saved_color, and its setting
function Annotations.rememberColor(hl, color)
    hl.view.highlight.saved_color = color
    G_reader_settings:saveSetting("highlight_color", color)
end

--- A note's comment set (nil or blank: removed), as ReaderBookmark:setBookmarkNote's Save:
--- a highlight that gains or loses its comment is counted as KOReader counts it
function Annotations.setNote(hl, item, text)
    local ui = hl.ui
    if text and not text:match("%S") then text = nil end
    local before = ui.bookmark.getBookmarkType(item)
    item.note = text
    hl:writePdfAnnotation("content", item, text or "")
    local after = ui.bookmark.getBookmarkType(item)
    if before ~= after then
        local gained = before == "highlight"
        ui:handleEvent(Event:new("AnnotationsModified",
            { item, nb_highlights_added = gained and -1 or 1, nb_notes_added = gained and 1 or -1 }))
    else
        ui.annotation:onAnnotationsModified({ item })
    end
    UIManager:setDirty(hl.dialog, "ui")
end

--- A note's colour changed, as ReaderHighlight:editHighlightColor
function Annotations.recolor(hl, item, color)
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

--- Saves KOReader's selection sel as a highlight; returns it. args:
--- - color: its colour, remembered as the marker's (nil: KOReader's saved one, as it is);
--- - note: its comment;
--- - extend: false to keep it as selected (KOReader's default extends it to the sentence's
---   punctuation, as its own Highlight button does);
--- - fields: the plugin's own fields to set on it;
--- - keep: true to keep the selection (the dictionary panel stays open on it).
function Annotations.saveSelection(hl, sel, args)
    args = args or {}
    local note = args.note
    if note ~= nil then sel.note = note end
    if args.color then
        sel.color = args.color
        Annotations.rememberColor(hl, args.color)
    end
    local index = hl:saveHighlight(args.extend ~= false)
    local item = index and hl.ui.annotation.annotations[index]
    -- Shim: the device's KOReader (v2026.07.2) extends the selection to the sentence's
    -- punctuation by putting a new one in its place, which hasn't the note, so the
    -- highlight was saved without it; newer KOReader extends it in place. The note is set
    -- on the saved highlight as an edit sets it. Not needed once the device runs a
    -- KOReader whose saveHighlight keeps selected_text's fields.
    if item and note and note:match("%S") and item.note ~= note then
        Annotations.setNote(hl, item, note)
    end
    if item then
        for k, v in pairs(args.fields or {}) do item[k] = v end
    end
    if not args.keep then hl:clear() end
    return item
end

--- A highlight moved to a new selection's ends, as KOReader's own Select mode extends one
--- (ReaderHighlight:extendSelection, then saveHighlight): deleted and saved again over the
--- new ends, keeping its date, style, colour and note, so KOReader fills in the rest as it
--- does for its own (chapter, epubcfi, PDF annotation, events), and the plugin's own fields
--- (PLUGIN_FIELDS). Returns the highlight as saved, a new item in KOReader's list.
function Annotations.moveHighlight(hl, item, sel)
    local index = Annotations.indexOf(hl, item)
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
    for _, k in ipairs(Annotations.PLUGIN_FIELDS) do new[k] = item[k] end
    for _, hook in ipairs(Annotations.MOVED_HOOKS) do hook(hl, item, new) end
    UIManager:setDirty(hl.dialog, "ui")
    return new
end

--- Dragging a highlight's ends (the popup's handles, Edit borders): an on_drag for the
--- handles, taking screen points (to_page maps them, for note mode's smaller page) to the
--- text between them and its boxes; an on_drop that moves the highlight there. state.item
--- is the highlight as it is after a drop, state.boxes the last boxes on the screen.
function Annotations.endsDrag(hl, item, to_page)
    to_page = to_page or function(p) return p end
    local state = { item = item }
    local pending
    local function on_drag(p0, p1)
        local new, boxes = Annotations.textBetween(hl, to_page(p0), to_page(p1))
        if not new then return end
        pending = new
        state.boxes = boxes
        return boxes
    end
    local function on_drop()
        if not pending then return end
        state.item = Annotations.moveHighlight(hl, state.item, pending)
        pending = nil
    end
    return on_drag, on_drop, state
end

return Annotations
