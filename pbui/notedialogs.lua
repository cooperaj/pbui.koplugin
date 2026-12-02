--[[--
The comment dialog (commentdialog.lua) for each thing it's opened for, in the state the
firmware's NotesViewComment.qml uses, and what its buttons change (through annotations.lua
and dictnote.lua):

- a new comment on KOReader's selection (the selection popup's and note mode's comment):
  saved as a highlight with its note, in the colour chosen;
- a highlight's comment: viewed (DELETE | EDIT), edited with its colour, or deleted (the
  highlight stays);
- a dictionary note's translation: viewed, edited or deleted (the rest stays a dictionary
  note), and its context: edited or deleted.

- a screenshot note's comment (snapnote.lua): added or edited, the note then a highlight
  on its word; deleted (or saved empty), back to a page bookmark.

Which of these a note gets is notekinds.lua's.
]]

local Annotations = require("pbui/annotations")
local CommentDialog = require("pbui/commentdialog")
local DictNote = require("pbui/dictnote")
local SnapNote = require("pbui/snapnote")

local UIManager = require("ui/uimanager")

local NoteDialogs = {}

-- The dialog in a state, with the marker colours to choose from
local function open(hl, state, args)
    args.state = state
    args.colors = Annotations.COLORS
    args.paint_color = function(name) return hl:getHighlightColor(name, nil, true) end
    CommentDialog:new(args):show()
end

--- A new comment on KOReader's selection sel: SAVE saves it as a highlight with its note,
--- in the colour chosen (color: the one ringed at first); on_saved after, on_cancel for
--- CANCEL
function NoteDialogs.newComment(hl, sel, args)
    open(hl, "Create", {
        color = args.color,
        highlighted_text = sel.text,
        on_save = function(text, chosen)
            Annotations.saveSelection(hl, sel, { color = chosen, note = text })
            if args.on_saved then args.on_saved() end
        end,
        on_cancel = args.on_cancel,
    })
end

--- A highlight's comment edited with its colour, or deleted (the highlight stays); with no
--- comment yet, one added
function NoteDialogs.editComment(hl, item, on_done)
    open(hl, item.note and "Edit" or "Create", {
        text = item.note,
        highlighted_text = item.text,
        color = item.color,
        on_save = function(text, chosen)
            Annotations.recolor(hl, item, chosen)
            Annotations.setNote(hl, item, text)
            if on_done then on_done() end
        end,
        on_delete = function()
            Annotations.setNote(hl, item, nil)
            if on_done then on_done() end
        end,
    })
end

--- A highlight's comment shown: DELETE removes it, EDIT edits it
--- A screenshot note's comment, added (Create) or edited (Edit, with DELETE); on_done
--- with the note as it then is, unless cancelled.
function NoteDialogs.snapshotComment(hl, item, on_done)
    local function done(new)
        UIManager:setDirty(hl.dialog, "ui")
        if on_done then on_done(new) end
    end
    local has = item.note ~= nil and item.note:match("%S") ~= nil
    open(hl, has and "Edit" or "Create", {
        text = has and item.note or nil,
        highlighted_text = item.drawer and item.text or (item.pbui_snapshot.word or {}).text,
        color = item.color or hl.view.highlight.saved_color,
        on_save = function(text, chosen)
            if text and text:match("%S") then
                done(SnapNote.addComment(hl.ui, item, text, chosen))
            else
                done(SnapNote.removeComment(hl.ui, item))
            end
        end,
        on_delete = function() done(SnapNote.removeComment(hl.ui, item)) end,
    })
end

--- A screenshot note's comment viewed (DELETE | EDIT): DELETE takes it back to a bookmark
--- (snapnote.lua), EDIT edits it as snapshotComment does.
function NoteDialogs.viewSnapshotComment(hl, item)
    open(hl, "View", {
        text = item.note or "",
        on_delete = function()
            SnapNote.removeComment(hl.ui, item)
            UIManager:setDirty(hl.dialog, "ui")
        end,
        on_edit = function() NoteDialogs.snapshotComment(hl, item) end,
    })
end

function NoteDialogs.viewComment(hl, item)
    open(hl, "View", {
        text = item.note or "",
        on_delete = function() Annotations.setNote(hl, item, nil) end,
        on_edit = function() NoteDialogs.editComment(hl, item) end,
    })
end

--- A dictionary note's translation edited, or deleted
-- args.on_done, if given, once a dialog has changed the note (a list showing it)
local function done(args)
    if args and args.on_done then args.on_done() end
end

function NoteDialogs.editTranslation(hl, item, args)
    open(hl, "EditTranslation", {
        text = DictNote.translation(item),
        highlighted_text = item.text,
        on_save = function(text) DictNote.setTranslation(hl, item, text); done(args) end,
        on_delete = function() DictNote.setTranslation(hl, item, nil); done(args) end,
    })
end

--- A dictionary note's translation shown: DELETE removes it, EDIT edits it
function NoteDialogs.viewTranslation(hl, item)
    open(hl, "ViewTranslation", {
        text = DictNote.translation(item),
        on_delete = function() DictNote.setTranslation(hl, item, nil) end,
        on_edit = function() NoteDialogs.editTranslation(hl, item) end,
    })
end

--- A dictionary note's context edited, or deleted
function NoteDialogs.editContext(hl, item, args)
    open(hl, "EditContext", {
        text = DictNote.contextText(item),
        highlighted_text = item.text,
        on_save = function(text) DictNote.setContext(hl, item, text); done(args) end,
        on_delete = function() DictNote.setContext(hl, item, nil); done(args) end,
    })
end

return NoteDialogs
