--[[--
The firmware's note icons (reader-qml/notes/NotesIcons.qml, in PageDecorator.qml; the
`highlight-note-icon`, `snapshot-two-notes` and `dict-note-icon-tap` captures): each note on
the page has an icon at the screen's left edge, level with its first line.

- Which: a highlight with a comment, reader_marks_notes_icons_comment; a dictionary note
  (dictionary.lua, Dictionary.isNote, as the notes tab tells), reader_marks_notes_icons_translation,
  with or without its translation (the firmware's Saved translation DELETE leaves it a
  dictionary note). A marker alone has none.
- How: the icon's ink alone (Draw.iconInk) at its size, defaultBorderWidth (dp(3)) in from the screen's edge and from
  the frame's edges, the frame that thick and black, over the page lightened by half;
  the frame centred on the note's first line. Shown while reading and in note mode, where
  the page is smaller (notemode.lua) but the icons are not: they stay at the screen's edge,
  level with the line where the smaller page shows it.
- Pressed (a tap or long press), the icon's _inv version, as the firmware's BitmapButton's
  pressedIcon: drawn straight onto the screen with a fast refresh of the icon alone (a
  repaint would draw the whole page again, slow on the device), then drawn back without a
  refresh as what it opens shows: that one's refresh covers it.
- A tap: the comment dialog's View state (Selection.viewComment). A long press on a
  comment's icon: the firmware's menu beside it (`note-icon-hold`), so far View comment,
  Edit comment, Delete comment, Edit borders and Delete note; its Add pencil is left out
  (KOReader has no pencil) and Add screenshot is still to come. A dictionary note's: its
  parts' (`dict-note-icon-hold`, `dict-note-icon-hold-full`): Edit saved translation while
  it has one (no delete here: that's the tap view's DELETE), Edit context and Delete
  context while it has a context, and Delete note.

Where each note's first line is comes from KOReader: ReaderView lists every highlight box
it draws in view.highlight.visible_boxes, which Selection.highlightBoxes reads; so the
icons are worked out as the page is drawn, after KOReader's own drawing.
]]

local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Choice = require("pbui/choice")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local NoteEdit = require("pbui/noteedit")
local Selection = require("pbui/selection")
local Theme = require("pbui/theme")

local dp = Theme.dp

local NoteIcons = {}

local ICONS = {
    comment = "reader_marks_notes_icons_comment",
    translation = "reader_marks_notes_icons_translation",
}

--- Which icon a note has, if any: "comment", "translation" or nil
function NoteIcons.kind(item)
    if not item or not item.drawer then return nil end
    if require("pbui/dictionary").isNote(item) then return "translation" end
    if item.note and item.note:match("%S") then return "comment" end
    return nil
end

-- The notes on the page as KOReader last drew it, in its order, each with its first line
-- (on the page as KOReader draws it)
local function notesShown(ui)
    local hl, view = ui.highlight, ui.view
    local boxes = view and view.highlight and view.highlight.visible_boxes
    if not (hl and boxes and ui.annotation) then return {} end
    local out, seen = {}, {}
    for _, b in ipairs(boxes) do
        local index = b.index
        if index and not seen[index] then
            seen[index] = true
            local item = ui.annotation.annotations[index]
            local kind = NoteIcons.kind(item)
            if kind then
                local first = Selection.highlightBoxes(hl, index)[1]
                if first then table.insert(out, { index = index, item = item, kind = kind, line = first }) end
            end
        end
    end
    return out
end

--- Draws the icons over the page just drawn: map, if given, takes a box on the page as
--- KOReader draws it to where it shows (note mode's smaller page). Remembered for taps.
function NoteIcons.paint(ui, bb, x, y, map)
    local shown = {}
    local border = dp(3)
    for _, n in ipairs(notesShown(ui)) do
        local name = ICONS[n.kind]
        local size = Icons.size(name)
        if size then
            local line = map and map(n.line) or n.line
            local w, h = size.w + 2 * border, size.h + 2 * border
            local frame = Geom:new{ x = x, y = y + line.y + math.floor((line.h - h) / 2), w = w, h = h }
            Draw.lighten(bb, frame.x, frame.y, frame.w, frame.h, 0.5)
            n.name = name
            n.inner = Geom:new{ x = frame.x + border, y = frame.y + border, w = size.w, h = size.h }
            -- Its ink alone, the lightened page showing through the rest, as the firmware's
            Draw.iconInk(bb, name, n.inner)
            bb:paintBorder(frame.x, frame.y, frame.w, frame.h, border, Theme.BLACK)
            n.frame = frame
            table.insert(shown, n)
        end
    end
    ui.pbui_note_icons = shown
end

--- The note whose icon is at pos on the screen, if any
function NoteIcons.at(ui, pos)
    for _, n in ipairs(ui.pbui_note_icons or {}) do
        if pos:intersectWith(n.frame) then return n end
    end
end

--- ReaderView's paintTo, once: the icons drawn after the page. In note mode the page is
--- drawn into the mode's own buffer, so it draws them itself (NoteMode:paintPage).
function NoteIcons.install(ui)
    local view = ui.view
    if not view or view.pbui_note_icons then return end
    view.pbui_note_icons = true
    local own = view.paintTo
    view.paintTo = function(v, bb, x, y)
        local ret = own(v, bb, x, y)
        if not ui.pbui_note_mode then NoteIcons.paint(ui, bb, x, y) end
        return ret
    end
end

-- Taps ------------------------------------------------------------------------------------

-- The icon pressed, then, on the next tick, drawn back and the action: the dialog or menu
-- it opens refreshes the screen, the icon unpressed with it
local function press(n, action)
    local bb = require("device").screen.bb
    local r = n.inner
    -- What's there kept, to put back exactly (the icons are partly transparent)
    local kept = Draw.buffer(r.w, r.h, bb)
    Draw.copyRaw(kept, bb, 0, 0, r.x, r.y, r.w, r.h)
    Draw.fill(bb, r.x, r.y, r.w, r.h, Theme.WHITE)
    Draw.icon(bb, n.name .. "_inv", r)
    UIManager:setDirty(nil, function() return "fast", n.frame end)
    UIManager:forceRePaint()
    UIManager:nextTick(function()
        Draw.copyRaw(bb, kept, r.x, r.y, 0, 0, r.w, r.h)
        kept:free()
        action()
    end)
    return true
end

function NoteIcons.onTap(ui, ges)
    local n = ges and ges.pos and NoteIcons.at(ui, ges.pos)
    if not n then return false end
    return press(n, function() Selection.viewComment(ui.highlight, n.item) end)
end

-- Edit borders: the highlight's handles, as note mode's Edit (to_screen and to_page map
-- between the screen and the page as KOReader draws it, for note mode's smaller page)
function NoteIcons.editBorders(ui, item, args)
    args = args or {}
    local hl = ui.highlight
    local index = Selection.indexOf(hl, item)
    local boxes = index and Selection.highlightBoxes(hl, index)
    if not (boxes and #boxes > 0) then return end
    local to_screen = args.to_screen or function(b) return b end
    local to_page = args.to_page or function(p) return p end
    local function shown(list)
        local out = {}
        for i, b in ipairs(list) do out[i] = to_screen(b) end
        return out
    end
    local pending
    if args.on_open then args.on_open() end
    NoteEdit:new{
        on_close = args.on_close,
        boxes = shown(boxes),
        on_drag = function(p0, p1)
            local new, new_boxes = Selection.textBetween(hl, to_page(p0), to_page(p1))
            if not new then return end
            pending = new
            return shown(new_boxes)
        end,
        on_action = function(action)
            if action ~= "cancel" and pending then
                item = Selection.moveHighlight(hl, item, pending)
            end
            if action == "comment" then Selection.editComment(hl, item) end
            UIManager:setDirty(hl.dialog, "ui")
        end,
    }:show()
end

--- The firmware's menu for a note, beside its icon. edit_args go to editBorders.
function NoteIcons.menu(ui, n, edit_args)
    local hl = ui.highlight
    local item = n.item
    local choices, actions = {}, {}
    local function add(text, icon, action)
        table.insert(choices, { text = text, icon = icon })
        table.insert(actions, action)
    end
    if n.kind == "translation" then
        local Dictionary = require("pbui/dictionary")
        local d = item.pbui_dict
        if d.senses then
            add(_("Edit saved translation"), "edit_dictionary_translation",
                function() Selection.editComment(hl, item) end)
        end
        if d.context then
            add(_("Edit context"), "edit_context", function() Selection.editContext(hl, item) end)
            add(_("Delete context"), "delete_context", function() Dictionary.setContext(hl, item, nil) end)
        end
    else
        add(_("View comment"), "note_comment", function() Selection.viewComment(hl, item) end)
        add(_("Edit comment"), "edit_comment", function() Selection.editComment(hl, item) end)
        add(_("Delete comment"), "reader_delete_comment", function() Selection.setNote(hl, item, nil) end)
        if ui.rolling then
            add(_("Edit borders"), "marker", function() NoteIcons.editBorders(ui, item, edit_args) end)
        end
    end
    add(_("Delete note"), "trash", function()
        local i = Selection.indexOf(hl, item)
        if i then hl:deleteHighlight(i) end
    end)
    Choice:new{
        choices = choices,
        beside = n.frame,
        on_choose = function(i) actions[i]() end,
    }:show()
end

function NoteIcons.onHold(ui, ges, edit_args)
    local n = ges and ges.pos and NoteIcons.at(ui, ges.pos)
    if not n then return false end
    return press(n, function() NoteIcons.menu(ui, n, edit_args) end)
end

return NoteIcons
