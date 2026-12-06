--[[--
Note mode's Edit (NotesModeMenu.qml's Edit, TextSelectionElements.qml with
NotesConfirmationPanel.qml): a mark's ends dragged by the selection's handles, then ×
(leave it as it was), ✓ (move the mark to the new ends) or comment (move it, then open the
comment dialog for it).

The marks and handles are the selection popup's (selectionpopup.lua), which this extends;
the mark itself stays drawn on the page under them until ✓. The panel is the firmware's
confirmation box: three buttons (tts_close, done, comment) split by lines three quarters
their height, in a square border (defaultBorderWidth), with no pointer. Where it goes is
TextSelectionElements' setApplyPanel: across the middle of a selection taller than two
panels, else a panel's height below its end, else just above its beginning; centred across
the page.

On the firmware's capture (note-edit): the box dp(159) x dp(57), its border dp(3).
]]

local Geom = require("ui/geometry")

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local SelectionPopup = require("pbui/notes/selectionpopup")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local NoteEdit = SelectionPopup:extend {
    name = "pbui_note_edit",
    -- Called with "cancel", "apply" or "comment"
    on_action = nil,
    -- Called as it closes, before on_action
    on_close = nil,
}

local BORDER = 3 -- defaultBorderWidth (global_values.js), in dp

function NoteEdit:init()
    -- Its handles always drag
    self.existing = true
    SelectionPopup.init(self)
end

function NoteEdit:layoutPanel()
    local border = math.max(1, dp(BORDER))
    self.border = border
    self.buttons = {
        { action = "cancel", icon = "tts_close", pressed = "tts_close_inv" },
        { action = "apply", icon = "done", pressed = "done_inv" },
        { action = "comment", icon = "comment", pressed = "comment_inv" },
    }
    local x = border
    local h = 0
    for i, b in ipairs(self.buttons) do
        local size = Icons.size(b.icon)
        b.dx, b.dy, b.size, b.w, b.h = x, border, size.w, size.w, size.h
        x = x + size.w + (i < #self.buttons and 1 or 0)
        h = math.max(h, size.h)
    end
    self.pw, self.ph = x + border, h + 2 * border
    self.cells = {}
end

-- setApplyPanel: from the handles' points (the line's foot at each end)
function NoteEdit:placePanel()
    local sw, sh = self.dimen.w, self.dimen.h
    local pw, ph = self.pw, self.ph
    local begin_y, end_y = self.points.begin.y, self.points["end"].y
    local px = math.floor((sw - pw) / 2)
    local py
    if end_y - begin_y > 2 * ph then
        py = begin_y + (end_y - begin_y - ph) / 2
    elseif end_y < sh - 2 * ph then
        py = end_y + ph
    else
        py = begin_y - self.points.begin.line_h - ph
    end
    py = math.floor(math.max(0, math.min(sh - ph, py)))
    self.panel = Geom:new { x = px, y = py, w = pw, h = ph }
    -- No pointer: what the popup's drawing and refreshes take in with it is the panel
    self.pointer = { rect = self.panel }
end

-- Its three buttons, each answering across its width down the whole panel (laid out again
-- when the panel is placed again)
function NoteEdit:layoutTargets()
    local p = self.panel
    self.targets = {}
    for i, b in ipairs(self.buttons) do
        local r = self:buttonRect(b)
        self.targets[i] = {
            id = b,
            rect = r,
            hit = Geom:new { x = r.x - 1, y = p.y, w = r.w + 1, h = p.h },
            action = function()
                self:close()
                self.on_action(b.action)
            end,
        }
    end
end

function NoteEdit:buttonRect(b)
    return Geom:new { x = self.panel.x + b.dx, y = self.panel.y + b.dy, w = b.w, h = b.h }
end

function NoteEdit:paintTo(bb)
    self:paintMarks(bb)
    if self.drag then return end
    local p, border = self.panel, self.border
    Draw.fill(bb, p.x, p.y, p.w, p.h, Theme.BLACK)
    Draw.fill(bb, p.x + border, p.y + border, p.w - 2 * border, p.h - 2 * border, Theme.WHITE)
    for i, b in ipairs(self.buttons) do
        local r = self:buttonRect(b)
        Draw.icon(bb, self.pressed == b and b.pressed or b.icon, r)
        if i < #self.buttons then
            local lh = math.floor(0.75 * b.h)
            Draw.fill(bb, r.x + r.w, r.y + math.floor((b.h - lh) / 2), 1, lh, Theme.BLACK)
        end
    end
end

-- Beside the panel, or on it between the buttons, the firmware's selection waits for one of
-- the three
function NoteEdit:onTapElse()
    return true
end

-- A long press or swipe away from the handles leaves it be, as a tap does
function NoteEdit:onHold(_args, ges)
    local which = self:handleUnder(ges.pos)
    if which then return self:startDrag(which, ges.pos) end
    return true
end

function NoteEdit:onSwipe(_args, ges)
    if self.drag then return self:endDrag() end
    local which = self:handleUnder(ges.pos)
    if which and ges.end_pos then
        self:startDrag(which, ges.pos)
        self:moveDrag(ges.end_pos)
        return self:endDrag()
    end
    return true
end

function NoteEdit:close()
    if self.closed then return end
    if self.on_close then self.on_close() end
    SelectionPopup.close(self)
end

-- Back, or the screen turning: ×
function NoteEdit:dismiss()
    self:close()
    if self.on_action then self.on_action("cancel") end
    return true
end

return NoteEdit
