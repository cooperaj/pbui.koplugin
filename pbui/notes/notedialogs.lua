--[[--
The comment dialog (commentdialog.lua) for each thing it's opened for, in the state the
firmware's NotesViewComment.qml uses, and what its buttons change (through annotations.lua
and dictnote.lua):

- a new comment on KOReader's selection (the selection popup's and note mode's comment):
  saved as a highlight with its note, in the colour chosen;
- a note's comment: viewed (DELETE | EDIT), added or edited with its colour, or deleted,
  as the note's kind saves it (a highlight's note, the highlight staying; a screenshot
  note's, the note then a highlight on its word, and back to a page bookmark without it:
  snapnote.lua);
- a dictionary note's translation: viewed, edited or deleted (the rest stays a dictionary
  note), and its context: edited or deleted.

Which of these a note gets is notekinds.lua's.
]]

local Annotations = require("pbui/notes/annotations")
local CommentDialog = require("pbui/notes/commentdialog")
local DictNote = require("pbui/dict/dictnote")

local NoteDialogs = {}

-- After a change: args.on_done (a list showing the note), with the note as it now is. The
-- page is redrawn by the change itself (Annotations.redrawPage). Every function here takes
-- args last, as notekinds.lua's actions do.
local function done(args, item)
    if args and args.on_done then args.on_done(item) end
end

-- The dialog in a state, with the marker colours to choose from
local function open(highlight, state, args)
    args.state = state
    args.colors = Annotations.COLORS
    args.paint_color = function(name)
        return highlight:getHighlightColor(name, nil, true)
    end
    CommentDialog:new(args):show()
end

--- A new comment on KOReader's selection sel: SAVE saves it as a highlight with its note,
--- in the colour chosen (color: the one ringed at first); on_saved after, on_cancel for
--- CANCEL
function NoteDialogs.newComment(highlight, sel, args)
    open(highlight, "Create", {
        color = args.color,
        highlighted_text = sel.text,
        on_save = function(text, chosen)
            Annotations.saveSelection(highlight, sel, { color = chosen, note = text })
            if args.on_saved then args.on_saved() end
        end,
        on_cancel = args.on_cancel,
    })
end

--- A note's comment added (Create) or edited with its colour (Edit, with DELETE), saved and
--- removed as its kind's `comment` says (notekinds.lua: a highlight's note, a screenshot
--- note's form). args.on_done(item) after a change, with the note as it then is.
function NoteDialogs.editComment(highlight, item, comment, args)
    local has = Annotations.hasComment(item)
    -- A note that isn't a highlight yet (a screenshot's bookmark) gets the marker's colour
    local color = item.color
    if not item.drawer then color = color or highlight.view.highlight.saved_color end
    open(highlight, has and "Edit" or "Create", {
        text = has and item.note or nil,
        highlighted_text = comment.quote(item),
        color = color,
        -- The dialog saves only a comment with text: an empty one is DELETE's
        on_save = function(text, chosen)
            done(args, comment.save(highlight, item, text, chosen))
        end,
        on_delete = function()
            done(args, comment.remove(highlight, item))
        end,
    })
end

--- A note's comment shown (DELETE | EDIT): DELETE removes it, EDIT edits it (editComment)
function NoteDialogs.viewComment(highlight, item, comment, args)
    open(highlight, "View", {
        text = item.note or "",
        on_delete = function()
            done(args, comment.remove(highlight, item))
        end,
        on_edit = function()
            NoteDialogs.editComment(highlight, item, comment, args)
        end,
    })
end

--- A dictionary note's translation edited, or deleted
function NoteDialogs.editTranslation(highlight, item, args)
    open(highlight, "EditTranslation", {
        text = DictNote.translation(item),
        highlighted_text = item.text,
        on_save = function(text)
            DictNote.setTranslation(highlight, item, text)
            done(args, item)
        end,
        on_delete = function()
            DictNote.setTranslation(highlight, item, nil)
            done(args, item)
        end,
    })
end

--- A dictionary note's translation shown: DELETE removes it, EDIT edits it
function NoteDialogs.viewTranslation(highlight, item, args)
    open(highlight, "ViewTranslation", {
        text = DictNote.translation(item),
        on_delete = function()
            DictNote.setTranslation(highlight, item, nil)
            done(args, item)
        end,
        on_edit = function()
            NoteDialogs.editTranslation(highlight, item, args)
        end,
    })
end

--- A dictionary note's context edited, or deleted
function NoteDialogs.editContext(highlight, item, args)
    open(highlight, "EditContext", {
        text = DictNote.contextText(item),
        highlighted_text = item.text,
        on_save = function(text)
            DictNote.setContext(highlight, item, text)
            done(args, item)
        end,
        on_delete = function()
            DictNote.setContext(highlight, item, nil)
            done(args, item)
        end,
    })
end

return NoteDialogs
