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
    local screen_w, screen_h = self.dimen.w, self.dimen.h
    local panel_w, panel_h = self.pw, self.ph
    local begin_y, end_y = self.points.begin.y, self.points["end"].y
    local panel_x = math.floor((screen_w - panel_w) / 2)
    local panel_y
    if end_y - begin_y > 2 * panel_h then
        panel_y = begin_y + (end_y - begin_y - panel_h) / 2
    elseif end_y < screen_h - 2 * panel_h then
        panel_y = end_y + panel_h
    else
        panel_y = begin_y - self.points.begin.line_h - panel_h
    end
    panel_y = math.floor(math.max(0, math.min(screen_h - panel_h, panel_y)))
    self.panel = Geom:new { x = panel_x, y = panel_y, w = panel_w, h = panel_h }
    -- No pointer: what the popup's drawing and refreshes take in with it is the panel
    self.pointer = { rect = self.panel }
end

-- Its three buttons, each answering across its width down the whole panel (laid out again
-- when the panel is placed again)
function NoteEdit:layoutTargets()
    local panel = self.panel
    self.targets = {}
    for i, button in ipairs(self.buttons) do
        local button_rect = self:buttonRect(button)
        self.targets[i] = {
            id = button,
            rect = button_rect,
            hit = Geom:new {
                x = button_rect.x - 1,
                y = panel.y,
                w = button_rect.w + 1,
                h = panel.h,
            },
            action = function()
                self:close()
                self.on_action(button.action)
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
    local panel, border = self.panel, self.border
    Draw.fill(bb, panel.x, panel.y, panel.w, panel.h, Theme.BLACK)
    Draw.fill(
        bb,
        panel.x + border,
        panel.y + border,
        panel.w - 2 * border,
        panel.h - 2 * border,
        Theme.WHITE
    )
    for i, button in ipairs(self.buttons) do
        local button_rect = self:buttonRect(button)
        Draw.icon(bb, self.pressed == button and button.pressed or button.icon, button_rect)
        if i < #self.buttons then
            local line_h = math.floor(0.75 * button.h)
            Draw.fill(
                bb,
                button_rect.x + button_rect.w,
                button_rect.y + math.floor((button.h - line_h) / 2),
                1,
                line_h,
                Theme.BLACK
            )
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
