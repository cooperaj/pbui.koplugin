--[[--
The firmware's note icons (reader-qml/notes/NotesIcons.qml, in PageDecorator.qml; the
`highlight-note-icon`, `snapshot-two-notes` and `dict-note-icon-tap` captures): each note on
the page has an icon at the screen's left edge, level with its first line.

- Which: the note's kind's margin_icon (notekinds.lua): a comment's, a dictionary
  note's translation icon, a screenshot's; a marker alone has none.
- How: the icon's ink alone (Draw.iconInk) at its size, defaultBorderWidth (dp(3)) in
  from the screen's edge and from the frame's edges, the frame that thick and black, over
  the page lightened by half; the frame centred on the note's first line. Shown while
  reading and in note mode, where the page is smaller (notemode.lua) but the icons are
  not: they stay at the screen's edge, level with the line where the smaller page shows it.
- Stacked: icons that would overlap (notes on lines close together) are stacked as a
  group, the frames sharing border lines, centred on the middle of where each would be
  (the `note-icons-stacked` and `note-icons-stacked-three` captures; the firmware's
  NotesIconsModel is given the border for this).
- Pressed (a tap or long press), the icon's _inv version, as the firmware's BitmapButton's
  pressedIcon: drawn straight onto the screen with a fast refresh of the icon alone (a
  repaint would draw the whole page again, slow on the device), then drawn back without a
  refresh as what it opens shows: that one's refresh covers it.
- A tap: the kind's view (the comment dialog's View or ViewTranslation state, a
  screenshot's preview). A long press: the firmware's menu beside the icon
  (`note-icon-hold`, `dict-note-icon-hold`, `snapshot-icon-hold`): the kind's items for
  the icon's menu (NoteKinds.menu), then Delete note.

Where each note's first line is comes from KOReader: ReaderView lists every highlight box
it draws in view.highlight.visible_boxes, which Annotations.highlightBoxes reads; so the
icons are worked out as the page is drawn, after KOReader's own drawing. A screenshot
note without a comment is a page bookmark, with no box: its line is its word's (the
firmware's icon is level with the word it ties the screenshot to), found as ReaderView
finds a highlight's (getPosFromXPointer to tell it's on the page, then
getScreenBoxesFromPositions; getPageBoxesFromPositions in a paged book).
]]

local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Annotations = require("pbui/notes/annotations")
local Choice = require("pbui/widgets/choice")
local Device = require("device")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local NoteEdit = require("pbui/notes/noteedit")
local NoteKinds = require("pbui/notes/notekinds")
local Patch = require("pbui/base/patch")
local ReadingMode = require("pbui/base/readingmode")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local NoteIcons = {}

-- The notes with an icon on the page as KOReader last drew it, in its order, each with its
-- kind and its first line (on the page as KOReader draws it)
local function notesShown(ui)
    local highlight, view = ui.highlight, ui.view
    local boxes = view and view.highlight and view.highlight.visible_boxes
    if not (highlight and boxes and ui.annotation) then return {} end
    local notes, seen = {}, {}
    for _index, box in ipairs(boxes) do
        local index = box.index
        if index and not seen[index] then
            seen[index] = true
            local item = ui.annotation.annotations[index]
            local kind = NoteKinds.of(item)
            if kind and kind.margin_icon then
                local first_line = Annotations.highlightBoxes(highlight, index)[1]
                if first_line then
                    table.insert(notes, {
                        index = index,
                        item = item,
                        kind = kind.id,
                        icon = kind.margin_icon,
                        line = first_line,
                    })
                end
            end
        end
    end
    -- Screenshot notes without a comment: page bookmarks, at their word
    local doc = ui.document
    local top, bottom
    if ui.rolling then
        top = doc:getCurrentPos()
        bottom = top + ui.dimen.h
    end
    for index, item in ipairs(ui.annotation.annotations) do
        local snap = item.pbui_snapshot
        if snap and not item.drawer and not seen[index] then
            local kind = NoteKinds.of(item)
            local word = snap.word or {}
            local pos0, pos1 = word.pos0 or item.page, word.pos1 or item.page
            local word_boxes
            if ui.rolling then
                local doc_pos = doc:getPosFromXPointer(pos0)
                if doc_pos and doc_pos >= top and doc_pos < bottom then
                    word_boxes = Annotations.screenBoxes(
                        highlight,
                        doc:getScreenBoxesFromPositions(pos0, pos1, true)
                    )
                end
            elseif item.page == view.state.page and type(pos0) == "table" then
                word_boxes = Annotations.screenBoxes(
                    highlight,
                    doc:getPageBoxesFromPositions(item.page, pos0, pos1),
                    item.page
                )
            end
            local first_line = word_boxes and word_boxes[1]
            if kind and kind.margin_icon and first_line then
                table.insert(notes, {
                    index = index,
                    item = item,
                    kind = kind.id,
                    icon = kind.margin_icon,
                    line = first_line,
                })
            end
        end
    end
    table.sort(notes, function(a, b)
        return a.line.y < b.line.y
    end)
    return notes
end

--- Draws the icons over the page just drawn: to_screen, if given, takes a box on the page as
--- KOReader draws it to where it shows (note mode's smaller page). Remembered for taps.
-- Each icon's frame's top: level with its line, but icons that would overlap stacked as
-- one group, the frames sharing borders, centred on the middle of where they'd each be
-- (the `note-icons-stacked` and `note-icons-stacked-three` captures); a group that then
-- overlaps the one above joins it. tops[i] for the notes in order of their lines.
local function stackTops(centres, heights, border)
    local groups = {}
    for i, centre in ipairs(centres) do
        table.insert(groups, { first = i, last = i, sum = centre, n = 1, h = heights[i] })
        while #groups > 1 do
            local group, above = groups[#groups], groups[#groups - 1]
            local g_top = group.sum / group.n - group.h / 2
            local above_bottom = above.sum / above.n + above.h / 2
            if g_top >= above_bottom - border then break end
            above.last, above.sum, above.n = group.last, above.sum + group.sum, above.n + group.n
            above.h = above.h + group.h - border
            table.remove(groups)
        end
    end
    local tops = {}
    for _index, group in ipairs(groups) do
        local top = math.floor(group.sum / group.n - group.h / 2 + 0.5)
        for i = group.first, group.last do
            tops[i] = top
            top = top + heights[i] - border
        end
    end
    return tops
end

function NoteIcons.paint(ui, bb, x, y, to_screen)
    local shown = {}
    local border = dp(3) -- defaultBorderWidth
    local notes = notesShown(ui)
    local centres, heights = {}, {}
    for i, note in ipairs(notes) do
        local size = Icons.size(note.icon)
        local line = to_screen and to_screen(note.line) or note.line
        note.size = size
        heights[i] = size.h + 2 * border
        centres[i] = y + line.y + line.h / 2
    end
    local tops = stackTops(centres, heights, border)
    for i, note in ipairs(notes) do
        local size = note.size
        local w, h = size.w + 2 * border, heights[i]
        local frame = Geom:new { x = x, y = tops[i], w = w, h = h }
        note.frame = frame
        note.inner = Geom:new { x = frame.x + border, y = frame.y + border, w = size.w, h = size.h }
        Draw.lighten(bb, frame.x, frame.y, frame.w, frame.h, 0.5)
        -- Its ink alone, the lightened page showing through the rest, as the firmware's
        Draw.iconInk(bb, note.icon, note.inner)
        bb:paintBorder(frame.x, frame.y, frame.w, frame.h, border, Theme.BLACK)
        table.insert(shown, note)
    end
    ui.pbui.state.note_icons = shown
end

--- The note whose icon is at pos on the screen, if any
function NoteIcons.at(ui, pos)
    for _index, note in ipairs(ui.pbui.state.note_icons or {}) do
        if pos:intersectWith(note.frame) then return note end
    end
end

--- ReaderView's paintTo, once: the icons drawn after the page. In note mode the page is
--- drawn into the mode's own buffer, so it draws them itself (NoteMode:paintPage).
function NoteIcons.install(ui)
    local view = ui.view
    if not view then return end
    Patch.wrap(view, "paintTo", function(original, v, bb, x, y)
        local ret = original(v, bb, x, y)
        if not ReadingMode.valueOf(ui, "note") then NoteIcons.paint(ui, bb, x, y) end
        return ret
    end, "note_icons")
end

-- Taps ------------------------------------------------------------------------------------

-- The icon pressed, then, on the next tick, drawn back and the action: the dialog or menu
-- it opens refreshes the screen, the icon unpressed with it
local function press(note, action)
    local bb = Device.screen.bb
    local rect = note.inner
    -- What's there kept, to put back exactly (the icons are partly transparent)
    local kept = Draw.buffer(rect.w, rect.h, bb)
    Draw.copyRaw(kept, bb, 0, 0, rect.x, rect.y, rect.w, rect.h)
    Draw.fill(bb, rect.x, rect.y, rect.w, rect.h, Theme.WHITE)
    Draw.icon(bb, note.icon .. "_inv", rect)
    UIManager:setDirty(nil, function()
        return "fast", note.frame
    end)
    UIManager:forceRePaint()
    UIManager:nextTick(function()
        Draw.copyRaw(bb, kept, rect.x, rect.y, 0, 0, rect.w, rect.h)
        kept:free()
        action()
    end)
    return true
end

function NoteIcons.onTap(ui, ges)
    local note = ges and ges.pos and NoteIcons.at(ui, ges.pos)
    if not note then return false end
    return press(note, function()
        NoteKinds.view(ui.highlight, note.item)
    end)
end

--- Edit borders: the highlight's handles, as note mode's Edit, then × ✓ or comment. args
--- (for note mode's smaller page): to_screen and to_page map between the screen and the
--- page as KOReader draws it; on_open and on_close around the handles.
function NoteIcons.editBorders(ui, item, args)
    args = args or {}
    local highlight = ui.highlight
    local index = Annotations.indexOf(highlight, item)
    local boxes = index and Annotations.highlightBoxes(highlight, index)
    if not (boxes and #boxes > 0) then return end
    local to_screen = args.to_screen or function(b)
        return b
    end
    local function shown(list)
        local out = {}
        for i, b in ipairs(list) do
            out[i] = to_screen(b)
        end
        return out
    end
    local drag, drop, state = Annotations.endsDrag(highlight, item, args.to_page)
    if args.on_open then args.on_open() end
    NoteEdit:new({
        on_close = args.on_close,
        boxes = shown(boxes),
        on_drag = function(p0, p1)
            local new_boxes = drag(p0, p1)
            return new_boxes and shown(new_boxes)
        end,
        on_action = function(action)
            if action ~= "cancel" then drop() end
            if action == "comment" then NoteKinds.edit(highlight, state.item) end
            -- The page without the handles, × too (a move redraws it anyway: in note mode
            -- the page is no longer frozen under them)
            UIManager:setDirty(highlight.dialog, "ui")
        end,
    }):show()
end

--- The firmware's menu for a note, beside its icon: its kind's items for the icon's menu,
--- then Delete note. edit_args go to editBorders.
function NoteIcons.menu(ui, note, edit_args)
    local highlight = ui.highlight
    local item = note.item
    local args = {
        edit_borders = function(it)
            NoteIcons.editBorders(ui, it, edit_args)
        end,
    }
    local choices = {}
    for _index, entry in ipairs(NoteKinds.menu(item, "icon", ui.rolling)) do
        table.insert(choices, {
            text = entry.text,
            icon = entry.icon,
            callback = function()
                entry.action(highlight, item, args)
            end,
        })
    end
    table.insert(choices, {
        text = _("Delete note"),
        icon = "trash",
        callback = function()
            NoteKinds.askDelete(highlight, item)
        end,
    })
    Choice:new({ choices = choices, beside = note.frame }):show()
end

function NoteIcons.onHold(ui, ges, edit_args)
    local note = ges and ges.pos and NoteIcons.at(ui, ges.pos)
    if not note then return false end
    return press(note, function()
        NoteIcons.menu(ui, note, edit_args)
    end)
end

return NoteIcons
