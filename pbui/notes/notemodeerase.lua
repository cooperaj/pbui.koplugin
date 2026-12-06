--[[--
Note mode's eraser (notemode.lua mixes it in: NoteModeErase.into), as the firmware's
(PenBridge; the Eraser plan's answers): a tap, or a drag across the page (no trail drawn),
acts when the finger lifts, on every highlight it touched (where several overlap, each).
Plain marks go at once; notes (a comment, a dictionary note, a screenshot with a comment:
NoteKinds.hasContent) are asked about in one question, never skipped (it keeps a note from
going by accident): one quoted, "This note contains the comment "…" Delete comment?" (cut
to 50 characters and "..."), more "Delete comments: n?"; YES deletes each entirely (a
screenshot with its files), NO leaves them. Margin icons and a screenshot with no comment
(nothing marked) aren't touched.

Uses note mode's toPage, bar, page and ui; keeps the drag's points in self.erasing.
]]

local UIManager = require("ui/uimanager")
local T = require("ffi/util").template
local _ = require("gettext")
local util = require("util")

local Annotations = require("pbui/notes/annotations")
local NoteKinds = require("pbui/notes/notekinds")
local PbMessage = require("pbui/widgets/pbmessage")

local NoteModeErase = {}

local QUOTE_CHARS = 50

function NoteModeErase:erasePan(ges)
    if not self.erasing then
        local start = ges.start_pos or ges.pos
        if start:intersectWith(self.bar) or start.y >= self.page.area_h then return true end
        self.erasing = { self:toPage(start) }
    end
    table.insert(self.erasing, self:toPage(ges.pos))
    return true
end

function NoteModeErase:eraseLift(ges)
    local points = self.erasing
    self.erasing = nil
    if ges and ges.pos then table.insert(points, self:toPage(ges.pos)) end
    self:erase(points)
    return true
end

--- Erases what the path (points on the page as KOReader draws it) touched: plain marks at
--- once, notes after the firmware's question
function NoteModeErase:erase(points)
    local highlight = self.ui.highlight
    local notes = {}
    for _index, item in ipairs(Annotations.highlightsAt(highlight, points)) do
        if NoteKinds.hasContent(item) then
            table.insert(notes, item)
        else
            NoteKinds.delete(highlight, item)
        end
    end
    UIManager:setDirty(self.ui, "ui")
    if #notes == 0 then return true end
    local text
    if #notes == 1 then
        -- The note's text quoted as the firmware's question quotes it: line breaks kept, cut at
        -- 50 characters
        local note = notes[1].note or ""
        local chars = util.splitToChars(note)
        if #chars > QUOTE_CHARS then note = table.concat(chars, "", 1, QUOTE_CHARS) .. "..." end
        text = T(_('This note contains the comment "%1"'), note) .. " " .. _("Delete comment?")
    else
        text = T(_("Delete comments: %1?"), #notes)
    end
    PbMessage.question {
        text = text,
        on_yes = function()
            for _index, item in ipairs(notes) do
                if Annotations.indexOf(highlight, item) then NoteKinds.delete(highlight, item) end
            end
            UIManager:setDirty(self.ui, "ui")
        end,
    }
    return true
end

--- Gives NoteMode these methods
function NoteModeErase.into(class)
    for name, fn in pairs(NoteModeErase) do
        if name ~= "into" then class[name] = fn end
    end
    return class
end

return NoteModeErase
