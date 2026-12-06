--[[--
The kinds of note, as the firmware tells them apart, and what each shows and does. Every
module that treats notes differently by kind asks here, never by the note's fields: the
margin icons and their menus (noteicons.lua), the notes tab's icons, filter and row menus
(notes.lua), the selection popup's and note mode's comment, bin and Clean (selection.lua,
notemode.lua), the eraser (notemode.lua).

A kind has:
- is(item): whether a note is of it (tried in KINDS' order: the first that matches);
- margin_icon: its icon at the page's edge (NotesIcons.qml), nil for none;
- list_icon: its icon in the notes tab;
- group: its notes-tab filter group (NotesFilterPopup.qml's);
- row: its notes-tab row's layout (noterows.lua): "text" (nil), "screenshot" or "dict";
- view(hl, item, args), edit(hl, item, args): its tap on the margin icon, and its edit
  (notedialogs.lua);
- comment: how its comment is saved and removed (Annotations.COMMENT, SnapNote.COMMENT),
  `{ save(hl, item, text, color), remove(hl, item) }`, each returning the note as it then is (a
  screenshot's changes form), and `quote(item)`, the text the comment dialog shows it's on; nil for
  a kind whose note isn't a comment (a dictionary note's parts are edited apart);
- menu(item): its own items in the firmware's menus for a note, as
  `{ text, icon, where, action(hl, item, args) }`: where says which menus show it (ICON,
  the margin icon's long press; ROW, a notes tab row's; BOTH), and every menu then ends
  with Delete note (NoteIcons.menu, NotesTab:rowChoices). args: on_done(item) once the note
  has changed (the item as it now is: a list showing it); edit_borders(item) and
  rename(item), what the menu's place does for them. rolling: only in a book KOReader
  lays out itself;
- delete(hl, item): its own delete, if not Annotations.delete (NoteKinds.delete, used by
  every Delete note);
- mark_comment = "new": note mode's mark menu offers Comment even with a comment, not
  View comment, and it starts a new comment over the same words, a second note (a
  commented screenshot's word, as the firmware's: user, 2026-12-03);
- clean(hl, item): its own note mode Clean, if not NoteKinds.delete (a commented
  screenshot's: the comment and its word's highlight go, the screenshot stays, user
  2026-12-03; the firmware's does nothing there). Its word's popup's bin deletes the whole
  note at once, as the firmware's (user, 2026-12-03), through NoteKinds.delete; so do its
  menus' Delete note and note mode's eraser, after their questions.

The screenshot notes (snapnote.lua) are two more kinds, tried first: one with a comment (a
highlight on its word) and one without (a page bookmark). Their margin icon is placed
from their word (noteicons.lua); a tap on it opens their preview, a long press the
firmware's menu for each. The notes tab lists them under Screenshots.
]]

local _ = require("gettext")

local Annotations = require("pbui/notes/annotations")
local DictNote = require("pbui/dict/dictnote")
local NoteDialogs = require("pbui/notes/notedialogs")
local PbMessage = require("pbui/widgets/pbmessage")
local SnapNote = require("pbui/snap/snapnote")
local SnapPreview = require("pbui/snap/snappreview")

local hasComment = Annotations.hasComment

local NoteKinds = {}

-- Which of the firmware's menus show an item
local ICON = { icon = true }
local ROW = { row = true }
local BOTH = { icon = true, row = true }
NoteKinds.ICON, NoteKinds.ROW, NoteKinds.BOTH = ICON, ROW, BOTH

-- A change made (the page redrawn by the change itself: Annotations.redrawPage): whoever asked
-- told, with the note as it now is
local function done(args, item)
    if args and args.on_done then args.on_done(item) end
end

-- Comments ----------------------------------------------------------------------------------

-- The comment dialog on a note, as its kind saves it (notedialogs.lua)
local function editComment(highlight, item, args)
    NoteDialogs.editComment(highlight, item, NoteKinds.of(item).comment, args)
end

local function viewComment(highlight, item, args)
    NoteDialogs.viewComment(highlight, item, NoteKinds.of(item).comment, args)
end

-- Menu items more than one kind has
local EDIT_COMMENT =
    { text = _("Edit comment"), icon = "edit_comment", where = BOTH, action = editComment }
local DELETE_COMMENT = {
    text = _("Delete comment"),
    icon = "reader_delete_comment",
    where = BOTH,
    action = function(highlight, item, args)
        done(args, NoteKinds.of(item).comment.remove(highlight, item))
    end,
}
local VIEW_COMMENT =
    { text = _("View comment"), icon = "note_comment", where = ICON, action = viewComment }
local EDIT_BORDERS = {
    text = _("Edit borders"),
    icon = "marker",
    where = ICON,
    rolling = true,
    action = function(_hl, item, args)
        args.edit_borders(item)
    end,
}
local ADD_COMMENT =
    { text = _("Add comment"), icon = "comment", where = BOTH, action = editComment }

-- Screenshots -------------------------------------------------------------------------------

-- A screenshot note's tap: its preview (snappreview.lua)
local function viewSnapshot(highlight, item)
    SnapPreview.open(highlight.ui, item)
end

local VIEW_SCREENSHOT =
    { text = _("View screenshot"), icon = "camera", where = ICON, action = viewSnapshot }
-- The notes tab's (the `notes-snapshot-row-menu` capture): the name the row shows
local RENAME_SCREENSHOT = {
    text = _("Rename screenshot"),
    icon = "rename",
    where = ROW,
    action = function(_hl, item, args)
        args.rename(item)
    end,
}

-- The kinds ---------------------------------------------------------------------------------

local KINDS = {
    -- A screenshot note with a comment: a highlight on its word
    {
        id = "snapshot_comment",
        is = function(item)
            return item.pbui_snapshot ~= nil and item.drawer ~= nil and hasComment(item)
        end,
        margin_icon = "reader_marks_notes_icons_snapshot_comment",
        list_icon = "note_screenshot",
        group = "screenshot",
        row = "screenshot",
        view = viewSnapshot,
        edit = editComment,
        comment = SnapNote.COMMENT,
        -- The `snapshot-comment-icon-hold` capture: the comment's items, Edit borders, then
        -- the screenshot's, then Delete note (with its files); the row's
        -- (`notes-snapshot-comment-row-menu`): Rename screenshot, Edit and Delete comment.
        -- Its comment taken away, the note goes back to a bookmark (snapnote.lua)
        menu = function()
            return {
                RENAME_SCREENSHOT,
                VIEW_COMMENT,
                EDIT_COMMENT,
                DELETE_COMMENT,
                EDIT_BORDERS,
                VIEW_SCREENSHOT,
                {
                    text = _("Delete screenshot"),
                    icon = "reader_delete_snapshot",
                    where = ICON,
                    action = function(highlight, it, args)
                        done(args, SnapNote.deleteScreenshot(highlight.ui, it))
                    end,
                },
            }
        end,
        delete = function(highlight, item)
            SnapNote.deleteAll(highlight.ui, item)
        end,
        clean = function(highlight, item)
            SnapNote.clean(highlight.ui, item)
        end,
        mark_comment = "new",
    },
    -- A screenshot note alone: a page bookmark at its word
    {
        id = "snapshot",
        is = function(item)
            return item.pbui_snapshot ~= nil
        end,
        margin_icon = "reader_marks_notes_icons_snapshot",
        list_icon = "note_screenshot",
        group = "screenshot",
        row = "screenshot",
        view = viewSnapshot,
        edit = editComment,
        comment = SnapNote.COMMENT,
        -- The `snapshot-icon-hold` capture: Add comment, View screenshot; the row's
        -- (`notes-snapshot-row-menu`): Add comment, Rename screenshot; then Delete note
        -- (with its files). Add comment only where there's a word to highlight.
        menu = function(item)
            local items = {}
            if SnapNote.canComment(item) then table.insert(items, ADD_COMMENT) end
            table.insert(items, RENAME_SCREENSHOT)
            table.insert(items, VIEW_SCREENSHOT)
            return items
        end,
        delete = function(highlight, item)
            SnapNote.deleteAll(highlight.ui, item)
        end,
    },
    -- A dictionary note (dictnote.lua): its translation and context, each edited apart
    {
        id = "translation",
        is = function(item)
            return item.drawer ~= nil and DictNote.is(item)
        end,
        margin_icon = "reader_marks_notes_icons_translation",
        list_icon = "note_translation",
        group = "dict",
        row = "dict",
        view = NoteDialogs.viewTranslation,
        edit = NoteDialogs.editTranslation,
        -- The `dict-note-icon-hold` and `dict-note-icon-hold-full` captures, and the row's
        -- (`notes-dict-row-menu`): no delete for the translation here (that's the view's
        -- DELETE). The row's Edit translated word is left out: it would edit the
        -- highlighted text (see NotesTab:rowChoices)
        menu = function(item)
            local dict_entry, items = item.pbui_dict, {}
            if dict_entry.senses then
                table.insert(items, {
                    text = _("Edit saved translation"),
                    icon = "edit_dictionary_translation",
                    where = BOTH,
                    action = NoteDialogs.editTranslation,
                })
            end
            if dict_entry.context then
                table.insert(items, {
                    text = _("Edit context"),
                    icon = "edit_context",
                    where = BOTH,
                    action = NoteDialogs.editContext,
                })
                table.insert(items, {
                    text = _("Delete context"),
                    icon = "delete_context",
                    where = BOTH,
                    action = function(highlight, chosen, args)
                        -- The firmware asks (capture `dict-icon-delete-context`)
                        PbMessage.question {
                            text = _("Are you sure you want to delete context?"),
                            no_text = _("Cancel"),
                            yes_text = _("OK"),
                            skippable = true,
                            on_yes = function()
                                DictNote.setContext(highlight, item, nil)
                                done(args, item)
                            end,
                        }
                    end,
                })
            end
            return items
        end,
    },
    -- A highlight with a comment (the firmware's comment)
    {
        id = "comment",
        is = function(item)
            return item.drawer ~= nil and hasComment(item)
        end,
        margin_icon = "reader_marks_notes_icons_comment",
        list_icon = "note_comment",
        group = "comment",
        view = viewComment,
        edit = editComment,
        comment = Annotations.COMMENT,
        -- The `note-icon-hold` capture (its Add pencil left out: KOReader has no pencil; Add
        -- screenshot to come); the row's: Edit and Delete comment (its Rename quote left
        -- out, see NotesTab:rowChoices)
        menu = function()
            return { VIEW_COMMENT, EDIT_COMMENT, DELETE_COMMENT, EDIT_BORDERS }
        end,
    },
    -- A highlight alone (the firmware's marker): no icon at the page's edge; the row's
    -- menu (`notes-highlight-row-menu`): Add comment
    {
        id = "highlight",
        is = function(item)
            return item.drawer ~= nil
        end,
        list_icon = "note_highlight",
        group = "highlight",
        edit = editComment,
        comment = Annotations.COMMENT,
        menu = function()
            return { ADD_COMMENT }
        end,
    },
}

--- A note's kind, or nil for a page bookmark
function NoteKinds.of(item)
    if not item then return nil end
    for _index, kind in ipairs(KINDS) do
        if kind.is(item) then return kind end
    end
end

--- A note's menu items for a place (ICON or ROW's key: "icon", "row"), in a book laid out
--- (rolling) or not
function NoteKinds.menu(item, place, rolling)
    local kind = NoteKinds.of(item)
    local items = {}
    for _index, entry in ipairs(kind and kind.menu(item) or {}) do
        if entry.where[place] and (rolling or not entry.rolling) then table.insert(items, entry) end
    end
    return items
end

--- A note shown as its margin icon's tap shows it; a marker alone, its comment added.
--- args as a menu action's.
function NoteKinds.view(highlight, item, args)
    local kind = NoteKinds.of(item)
    if not kind then return end
    return (kind.view or kind.edit)(highlight, item, args)
end

--- Whether note mode's mark menu offers View comment for a note, rather than Comment
function NoteKinds.markViews(item)
    local kind = NoteKinds.of(item)
    return Annotations.hasComment(item) and not (kind and kind.mark_comment == "new")
end

--- Note mode's mark menu's View comment or Comment: the note's comment shown (its kind's
--- view), added (its edit), or, for a kind with mark_comment = "new", a new comment over
--- the same words, saved as a note of its own. args: on_cancel, on_saved (a new one's).
function NoteKinds.markComment(highlight, item, args)
    if NoteKinds.markViews(item) then return NoteKinds.view(highlight, item) end
    local kind = NoteKinds.of(item)
    if not (kind and kind.mark_comment == "new" and Annotations.hasComment(item)) then
        return NoteKinds.edit(highlight, item)
    end
    args = args or {}
    NoteDialogs.newComment(highlight, Annotations.selectAgain(highlight, item), {
        color = highlight.view.highlight.saved_color,
        on_saved = args.on_saved,
        on_cancel = function()
            highlight:clear()
            if args.on_cancel then args.on_cancel() end
        end,
    })
end

--- Note mode's Clean on a note's mark: its kind's own clean (a commented screenshot keeps
--- its screenshot), else the note deleted (NoteKinds.delete)
function NoteKinds.clean(highlight, item)
    local kind = NoteKinds.of(item)
    if kind and kind.clean then return kind.clean(highlight, item) end
    NoteKinds.delete(highlight, item)
end

--- Whether a note carries something not seen on the page (a comment, a dictionary note's
--- parts, a screenshot): the firmware's eraser asks before it goes, a plain mark doesn't
function NoteKinds.hasContent(item)
    return hasComment(item) or DictNote.is(item) or item.pbui_snapshot ~= nil
end

--- A note deleted entirely: its kind's own delete (a screenshot's takes its files), else
--- Annotations.delete
function NoteKinds.delete(highlight, item)
    local kind = NoteKinds.of(item)
    if kind and kind.delete then return kind.delete(highlight, item) end
    Annotations.delete(highlight, item)
end

--- Delete note, as the firmware's menus give it (a margin icon's, a notes tab row's): asked
--- first, "Delete note, are you sure?" CANCEL | OK (capture `dict-icon-delete-note`; user:
--- wherever Delete note is), skippable; then NoteKinds.delete and args.on_done (with nil:
--- the note is gone)
function NoteKinds.askDelete(highlight, item, args)
    PbMessage.question {
        text = _("Delete note, are you sure?"),
        no_text = _("Cancel"),
        yes_text = _("OK"),
        skippable = true,
        on_yes = function()
            NoteKinds.delete(highlight, item)
            done(args, nil)
        end,
    }
end

--- A note edited, as the selection popup's comment edits it. args.on_done as a menu's.
function NoteKinds.edit(highlight, item, args)
    local kind = NoteKinds.of(item)
    if kind then kind.edit(highlight, item, args) end
end

return NoteKinds
