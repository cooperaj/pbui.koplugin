--[[--
The kinds of note, as the firmware tells them apart, and what each shows and does. Every
module that treats notes differently by kind asks here: the margin icons and their menus
(noteicons.lua), the notes tab's icons and filter (notes.lua), the selection popup's and
note mode's comment (selection.lua, notemode.lua).

A kind has:
- is(item): whether a note is of it (tried in KINDS' order: the first that matches);
- margin_icon: its icon at the page's edge (NotesIcons.qml), nil for none;
- list_icon: its icon in the notes tab;
- group: its notes-tab filter group (NotesFilterPopup.qml's);
- view(hl, item), edit(hl, item): its tap on the margin icon, and its edit (notedialogs.lua);
- menu(item): its own items in the margin icon's long-press menu, as
  `{ text, icon, action(hl, item, args) }` (every menu then ends with Delete note,
  NoteIcons.menu).

- in_list: false to leave it out of the notes tab;
- menu = false: no long-press menu at all;
- delete(hl, item): its own delete, if not Annotations.delete (NoteKinds.delete, used by
  every Delete note);
- deletable = false: no bin in its word's popup and no Clean in note mode's mark menu
  (a screenshot note's: user, 2026-11-30; it's deleted from its preview or menus). Note
  mode's eraser takes it, through NoteKinds.delete, after its question.

The screenshot notes (snapnote.lua) are two more kinds, tried first: one with a comment (a
highlight on its word) and one without (a page bookmark). Their margin icon is placed
from their word (noteicons.lua); a tap on it opens their preview, a long press the
firmware's menu for each. The notes tab lists them under Screenshots.
]]

local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Annotations = require("pbui/annotations")
local DictNote = require("pbui/dictnote")
local NoteDialogs = require("pbui/notedialogs")
local PbMessage = require("pbui/pbmessage")
local SnapNote = require("pbui/snapnote")
local SnapPreview = require("pbui/snappreview")

local function hasComment(item)
    return item.note ~= nil and item.note:match("%S") ~= nil
end

-- A screenshot note's tap: its preview (snappreview.lua)
local function viewSnapshot(hl, item)
    SnapPreview.open(hl.ui, item)
end

-- A screenshot note's Delete note: the note and its files
local function deleteSnapshot(hl, item)
    SnapNote.deleteAll(hl.ui, item)
    UIManager:setDirty(hl.dialog, "ui")
end

local KINDS = {
    -- A screenshot note with a comment: a highlight on its word
    {
        id = "snapshot_comment",
        is = function(item) return item.pbui_snapshot ~= nil and item.drawer ~= nil and hasComment(item) end,
        margin_icon = "reader_marks_notes_icons_snapshot_comment",
        list_icon = "note_screenshot",
        group = "screenshot",
        view = viewSnapshot,
        edit = NoteDialogs.snapshotComment,
        -- The `snapshot-comment-icon-hold` capture: the comment's items, Edit borders, then
        -- the screenshot's, then Delete note (with its files). Its comment taken away, the
        -- note goes back to a bookmark (snapnote.lua)
        menu = function()
            return {
                { text = _("View comment"), icon = "note_comment", action = NoteDialogs.viewSnapshotComment },
                { text = _("Edit comment"), icon = "edit_comment", action = NoteDialogs.snapshotComment },
                { text = _("Delete comment"), icon = "reader_delete_comment",
                  action = function(hl, it)
                      SnapNote.removeComment(hl.ui, it)
                      UIManager:setDirty(hl.dialog, "ui")
                  end },
                { text = _("Edit borders"), icon = "marker", rolling = true,
                  action = function(_, it, args) args.edit_borders(it) end },
                { text = _("View screenshot"), icon = "camera", action = viewSnapshot },
                { text = _("Delete screenshot"), icon = "reader_delete_snapshot",
                  action = function(hl, it)
                      SnapNote.deleteScreenshot(hl.ui, it)
                      UIManager:setDirty(hl.dialog, "ui")
                  end },
            }
        end,
        delete = deleteSnapshot,
        deletable = false,
    },
    -- A screenshot note alone: a page bookmark at its word
    {
        id = "snapshot",
        is = function(item) return item.pbui_snapshot ~= nil end,
        margin_icon = "reader_marks_notes_icons_snapshot",
        list_icon = "note_screenshot",
        group = "screenshot",
        view = viewSnapshot,
        edit = NoteDialogs.snapshotComment,
        -- The `snapshot-icon-hold` capture: Add comment, View screenshot, then Delete note
        -- (with its files)
        menu = function(item)
            local items = {}
            if SnapNote.canComment(item) then
                table.insert(items, { text = _("Add comment"), icon = "comment",
                    action = function(hl, it) NoteDialogs.snapshotComment(hl, it) end })
            end
            table.insert(items, { text = _("View screenshot"), icon = "camera", action = viewSnapshot })
            return items
        end,
        delete = deleteSnapshot,
        deletable = false,
    },
    -- A dictionary note (dictnote.lua): its translation and context, each edited apart
    {
        id = "translation",
        is = function(item) return item.drawer ~= nil and DictNote.is(item) end,
        margin_icon = "reader_marks_notes_icons_translation",
        list_icon = "note_translation",
        group = "dict",
        view = NoteDialogs.viewTranslation,
        edit = NoteDialogs.editTranslation,
        -- The `dict-note-icon-hold` and `dict-note-icon-hold-full` captures: no delete for
        -- the translation here (that's the view's DELETE)
        menu = function(item)
            local d, items = item.pbui_dict, {}
            if d.senses then
                table.insert(items, { text = _("Edit saved translation"), icon = "edit_dictionary_translation",
                    action = NoteDialogs.editTranslation })
            end
            if d.context then
                table.insert(items, { text = _("Edit context"), icon = "edit_context",
                    action = NoteDialogs.editContext })
                table.insert(items, { text = _("Delete context"), icon = "delete_context",
                    action = function(hl, it)
                        -- The firmware asks (capture `dict-icon-delete-context`)
                        PbMessage.question{
                            text = _("Are you sure you want to delete context?"),
                            no_text = _("Cancel"), yes_text = _("OK"), skippable = true,
                            on_yes = function() DictNote.setContext(hl, it, nil) end,
                        }
                    end })
            end
            return items
        end,
    },
    -- A highlight with a comment (the firmware's comment)
    {
        id = "comment",
        is = function(item) return item.drawer ~= nil and hasComment(item) end,
        margin_icon = "reader_marks_notes_icons_comment",
        list_icon = "note_comment",
        group = "comment",
        view = NoteDialogs.viewComment,
        edit = NoteDialogs.editComment,
        -- The `note-icon-hold` capture; its Add pencil left out (KOReader has no pencil),
        -- Add screenshot to come
        menu = function()
            return {
                { text = _("View comment"), icon = "note_comment", action = NoteDialogs.viewComment },
                { text = _("Edit comment"), icon = "edit_comment", action = NoteDialogs.editComment },
                { text = _("Delete comment"), icon = "reader_delete_comment",
                  action = function(hl, it) Annotations.setNote(hl, it, nil) end },
                { text = _("Edit borders"), icon = "marker", rolling = true,
                  action = function(_, it, args) args.edit_borders(it) end },
            }
        end,
    },
    -- A highlight alone (the firmware's marker): no icon at the page's edge
    {
        id = "highlight",
        is = function(item) return item.drawer ~= nil end,
        list_icon = "note_highlight",
        group = "highlight",
        edit = NoteDialogs.editComment,
        menu = function() return {} end,
    },
}

local NoteKinds = {}

--- A note's kind, or nil for a page bookmark
function NoteKinds.of(item)
    if not item then return nil end
    for _, kind in ipairs(KINDS) do
        if kind.is(item) then return kind end
    end
end

--- A note shown as its margin icon's tap shows it; a marker alone, its comment added
function NoteKinds.view(hl, item)
    local kind = NoteKinds.of(item)
    if not kind then return end
    return (kind.view or kind.edit)(hl, item)
end

--- Whether a note's word offers a highlight's own deleting (the popup's bin, Clean)
function NoteKinds.deletable(item)
    local kind = NoteKinds.of(item)
    return not (kind and kind.deletable == false)
end

--- Whether a note carries something not seen on the page (a comment, a dictionary note's
--- parts, a screenshot): the firmware's eraser asks before it goes, a plain mark doesn't
function NoteKinds.hasNote(item)
    return hasComment(item) or DictNote.is(item) or item.pbui_snapshot ~= nil
end

--- A note deleted entirely: its kind's own delete (a screenshot's takes its files), else
--- Annotations.delete
function NoteKinds.delete(hl, item)
    local kind = NoteKinds.of(item)
    if kind and kind.delete then return kind.delete(hl, item) end
    Annotations.delete(hl, item)
end

--- Delete note, as the firmware's menus give it (a margin icon's, a notes tab row's): asked
--- first, "Delete note, are you sure?" CANCEL | OK (capture `dict-icon-delete-note`; user:
--- wherever Delete note is), skippable; then NoteKinds.delete and on_deleted
function NoteKinds.askDelete(hl, item, on_deleted)
    PbMessage.question{
        text = _("Delete note, are you sure?"),
        no_text = _("Cancel"), yes_text = _("OK"), skippable = true,
        on_yes = function()
            NoteKinds.delete(hl, item)
            if on_deleted then on_deleted() end
        end,
    }
end

--- A note edited, as the selection popup's comment edits it
function NoteKinds.edit(hl, item)
    local kind = NoteKinds.of(item)
    if kind then kind.edit(hl, item) end
end

return NoteKinds
