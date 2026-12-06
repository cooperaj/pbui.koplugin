--[[--
The firmware's popup for selected text (TextSelectionColorPanel.qml), with the selection's
marks (TextSelectionElements.qml): a bar under the selected text and a handle hanging from
each end, and the panel above the selection pointing at it, or below when there's no room.

The panel's top row is comment, ··· (in place of the firmware's pen: KOReader's own
highlight menu, with what the firmware's popup hasn't got), web search and dictionary;
under a line, the four highlight colours with the current one ringed, and for an existing
highlight a bin.

The panel dp(163) high, made even (TextSelectionColorPanel.qml), its width from its buttons;
the colours' cells dp(50.13) plus dp(10.66) each side (ColorPalette.qml). The reader draws
the selection's bar itself, not in QML: dp(3.68) under the text on the firmware's captures.

The handles drag, as the firmware's (TextSelectionElements.qml's mouse area): a press
within half a handle's size of it picks it up, the panel goes, the handle follows the finger
in A2 while the selection follows it (on_drag), and when it's let go A2 ends, the marks
settle on the new selection (on_drop) and the panel comes back.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local A2 = require("pbui/device/a2")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Overlay = require("pbui/base/overlay")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local SelectionPopup = Overlay:extend {
    name = "pbui_selection_popup",
    -- The selection's boxes on the screen, in reading order
    boxes = nil,
    -- For an existing highlight: there's a bin, and the comment icon shows if it has a note
    existing = false,
    -- false: an existing highlight without the bin (a screenshot note's word)
    deletable = true,
    has_note = false,
    -- The highlight colours, by KOReader's names, and the one to ring
    colors = nil,
    current_color = nil,
    -- color_name -> a Blitbuffer colour, to paint it
    paint_color = nil,
    -- Called with "comment", "more", "web", "dictionary", "delete" or ("color", name)
    on_action = nil,
    -- Called when it's closed without an action
    on_dismiss = nil,
    -- Called while a handle is dragged with the selection's two ends, points on the screen
    -- in its text (beginning, end); returns the new selection's boxes, or nil to keep it.
    -- Without it the handles don't drag.
    on_drag = nil,
    -- Called when a dragged handle is let go
    on_drop = nil,
}

local BORDER = 4.32 -- defaultDialogBorderThickness, in dp
local BAR = 3.68 -- the bar under the selection

function SelectionPopup:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    -- The colour circles get InkView's colour boost (see Contents:layout)
    self.dithered = true
    self:keys { Close = "Back" }
    self:layoutMarks()
    self:layoutPanel()
    self:placePanel()
    self:layoutTargets()
    self:listen { "tap", "hold", "swipe", "pan", "pan_release", "hold_pan", "hold_release" }
end

-- What a tap takes on the panel, in the order they're tried: the buttons, each answering
-- across its share of the top row, the colours, the bin. A handle comes first, in
-- controlAt and onTap (where it is changes as it's dragged). Laid out again when the panel
-- is placed again.
function SelectionPopup:layoutTargets()
    local panel = self.panel
    local function target(control, rect, hit, ...)
        local args = { ... }
        return {
            id = control,
            rect = rect,
            hit = hit,
            action = function()
                self:close()
                self.on_action(unpack(args))
            end,
        }
    end
    self.targets = {}
    local function add(t)
        table.insert(self.targets, t)
    end
    for i, button in ipairs(self.buttons) do
        local x0 = i == 1 and panel.x
            or panel.x
                + math.floor((self.buttons[i - 1].dx + self.buttons[i - 1].size + button.dx) / 2)
        local next_button = self.buttons[i + 1]
        local x1 = next_button
                and panel.x + math.floor((button.dx + button.size + next_button.dx) / 2)
            or panel.x + panel.w
        add(
            target(
                button,
                self:buttonRect(button),
                Geom:new { x = x0, y = panel.y, w = x1 - x0, h = math.floor(panel.h / 2) },
                button.action
            )
        )
    end
    for _i, c in ipairs(self.cells) do
        local r = self:cellRect(c)
        add(target(c, r, nil, "color", c.name))
    end
    if self.trash then
        local t = self.trash
        local r = Geom:new { x = panel.x + t.dx, y = panel.y + t.dy, w = t.size, h = t.size }
        add(target(t, r, nil, "delete"))
    end
end

-- The marks ------------------------------------------------------------------------------

-- A handle's look and place at a point, by its state (SelectionPointer.qml's adjustObject)
local HANDLE_STATES = {
    TopLeft = { turn = 2, mirror = false },
    TopRight = { turn = 2, mirror = true },
    BottomLeft = { turn = 0, mirror = true },
    BottomRight = { turn = 0, mirror = false },
}

local function handleAt(point_x, point_y, state)
    local handle_state = HANDLE_STATES[state]
    local widget =
        Icons.turnedWidget("social_highlighter_first", handle_state.turn, handle_state.mirror)
    local size = widget and widget:getSize() or { w = dp(24), h = dp(39) }
    local x, y
    -- TopRight, BottomRight: to the point's left
    if handle_state.mirror == (handle_state.turn == 2) then
        x = point_x - size.w
    else
        x = point_x
    end
    y = handle_state.turn == 2 and point_y or point_y - size.h
    return {
        widget = widget,
        state = state,
        rect = Geom:new { x = x, y = y, w = size.w, h = size.h },
    }
end

-- A handle at its point, facing as SelectionElements' setHighlighterBegin/End would have it
function SelectionPopup:placeHandle(which, point_x, point_y)
    local screen_w, screen_h = self.dimen.w, self.dimen.h
    local handle_size = Icons.size("social_highlighter_first", dp(24), dp(39))
    local handle_w, handle_h = handle_size.w, handle_size.h
    local low = point_y >= screen_h - 2 * handle_h
    if which == "begin" then
        if point_x < handle_w then
            return handleAt(point_x, point_y, low and "BottomLeft" or "TopLeft")
        end
        return handleAt(point_x, point_y, low and "BottomRight" or "TopRight")
    end
    if point_x > screen_w - handle_w then
        return handleAt(point_x, point_y, low and "BottomRight" or "TopRight")
    end
    return handleAt(point_x, point_y, low and "BottomLeft" or "TopLeft")
end

function SelectionPopup:layoutMarks()
    local first, last = self.boxes[1], self.boxes[#self.boxes]
    self.bar_h = math.max(1, dp(BAR))
    -- The beginning: the first box's bottom left; the end: the last box's bottom right
    self.points = {
        begin = { x = first.x, y = first.y + first.h, line_h = first.h },
        ["end"] = { x = last.x + last.w, y = last.y + last.h, line_h = last.h },
    }
    for _index, which in ipairs { "begin", "end" } do
        local pt = self.points[which]
        self[which] = self:placeHandle(which, pt.x, pt.y)
    end
    self.line_h = first.h
end

--- The marks alone, for a selection being made (no panel): see selection.lua
function SelectionPopup.marks(boxes)
    local popup = setmetatable({
        boxes = boxes,
        dimen = Geom:new { x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() },
    }, { __index = SelectionPopup })
    popup:layoutMarks()
    return popup
end

-- The marks: a bar under each line, and the handles
function SelectionPopup:paintMarks(bb)
    for _index, box in ipairs(self.boxes) do
        Draw.fill(bb, box.x, box.y + box.h, box.w, self.bar_h, Theme.BLACK)
    end
    for _index, h in ipairs { self.begin, self["end"] } do
        if h.widget then h.widget:paintTo(bb, h.rect.x, h.rect.y) end
    end
end

-- The panel ------------------------------------------------------------------------------

function SelectionPopup:layoutPanel()
    local border = dp(BORDER)
    self.border = border
    local panel_h = dp(163)
    panel_h = panel_h + panel_h % 2
    local icon = Theme.icon_size
    self.buttons = {
        {
            action = "comment",
            icon = self.has_note and "edit_comment" or "comment",
            pressed = self.has_note and "edit_comment_inv" or "comment_inv",
        },
        { action = "more", icon = "more", pressed = "more_inv" },
        { action = "web", icon = "social_google", pressed = "social_google_f" },
        {
            action = "dictionary",
            icon = "desktop_app_dictionary",
            pressed = "desktop_app_dictionary_f",
        },
    }
    local button_count = #self.buttons
    local side_margin = dp(21.33)
    local btns_w = button_count * icon
    local top_w = btns_w + side_margin * (button_count + 1)
    -- The palette (ColorPalette.qml): cells around each circle
    local button_size = dp(50.13)
    local cell_w, cell_h = button_size + 2 * dp(10.66), button_size + 2 * dp(8.53)
    local pal_w = #self.colors * cell_w
    local gap = dp(10.66)
    -- The bin, for a highlight that may be deleted from here
    local has_trash = self.existing and self.deletable ~= false
    local bottom_w = pal_w + (has_trash and icon + gap or 0)
    local panel_w = (top_w > bottom_w and top_w or bottom_w + 3 * gap) + 2 * border
    panel_w = math.min(panel_w, self.dimen.w - 2 * dp(8))
    self.pw, self.ph = panel_w, panel_h
    -- Offsets inside the panel
    local btn_margin = (panel_w - btns_w - 2 * border) / (button_count + 1)
    local top_margin = math.floor((panel_h / 2 + border - icon) / 2)
    for i, b in ipairs(self.buttons) do
        b.dx = math.floor(border + i * btn_margin + (i - 1) * icon)
        b.dy = top_margin
        b.size = icon
    end
    local part_margin = (panel_w - bottom_w - 2 * border) / (2 + (has_trash and 1 or 0))
    local pal_x = math.floor(part_margin + border)
    local pal_y = panel_h - math.floor((panel_h / 2 + border - cell_h) / 2) - cell_h
    self.cells = {}
    for i, name in ipairs(self.colors) do
        self.cells[i] = {
            name = name,
            dx = pal_x + math.floor((i - 1) * cell_w),
            dy = pal_y,
            w = math.floor(cell_w),
            h = math.floor(cell_h),
        }
    end
    self.trash = nil
    if has_trash then
        self.trash = {
            action = "delete",
            icon = "trash",
            pressed = "ps_trash_inv",
            size = icon,
            dx = math.floor(pal_x + pal_w + gap),
            dy = math.floor(pal_y + (cell_h - icon) / 2),
        }
    end
end

-- Where the panel goes (TextSelectionElements.qml's setSelectionPanel, TextSelectionView.qml's
-- centerChanged)
function SelectionPopup:placePanel()
    local screen_w, screen_h = self.dimen.w, self.dimen.h
    local panel_h, panel_w = self.ph, self.pw
    local begin_rect, end_rect = self.begin.rect, self["end"].rect
    local line_h = self.line_h
    -- The pointer below the panel reaches its length less the border past the panel's
    -- bottom: the panel goes that much higher, so its tip ends at the word's top, as on the
    -- firmware (the `highlight-hold` capture), rather than over it (on the device the
    -- pointer's transparent corners come out white, and hid the top of a highlight)
    local base = Icons.size("context_menu_pointer", dp(12), dp(17))
    local reach = base.w - self.border
    local state, centered = "Bottom", false
    local center_y = begin_rect.y
    local y_shift = -panel_h - line_h - reach
    if center_y < panel_h + line_h + reach then
        state = "Top"
        y_shift = end_rect.h + dp(10.67)
        center_y = end_rect.y
        if center_y > screen_h - 4 * panel_h / 3 - line_h then
            state, y_shift, centered = "Bottom", -panel_h, true
            center_y = (begin_rect.y + end_rect.y) / 2
        end
    elseif center_y > screen_h - panel_h - line_h then
        center_y = (begin_rect.y + end_rect.y) / 2
    end
    center_y = math.floor(center_y)
    center_y = center_y + center_y % 2
    local center_x = (begin_rect.x + begin_rect.w + end_rect.x) / 2
    if begin_rect.y ~= end_rect.y then
        if state == "Top" then
            center_x = end_rect.x / 2
        elseif centered then
            center_x = screen_w / 2
        else
            center_x = (screen_w + begin_rect.x + begin_rect.w) / 2
        end
    end
    local panel_cx =
        math.max(panel_w / 2 + dp(8), math.min(screen_w - panel_w / 2 - dp(8), center_x))
    local panel_x = math.floor(panel_cx - panel_w / 2)
    local panel_y = math.max(0, math.min(screen_h - panel_h, center_y + y_shift))
    self.panel = Geom:new { x = panel_x, y = panel_y, w = panel_w, h = panel_h }
    self.state = state
    -- The pointer: context_menu_pointer turned to point down (or up), placed as the QML's
    -- rotation about a corner leaves it
    local nose_cx = math.max(dp(36), math.min(panel_w - dp(36), center_x - panel_x))
    local base_w, base_h = base.w, base.h
    if state == "Bottom" then
        self.pointer = {
            widget = Icons.turnedWidget("context_menu_pointer", 3),
            rect = Geom:new {
                x = panel_x + math.floor(nose_cx - base_h / 2 - (base_h - base_w)),
                y = panel_y + panel_h - self.border,
                w = base_h,
                h = base_w,
            },
        }
    else
        self.pointer = {
            widget = Icons.turnedWidget("context_menu_pointer", 1),
            rect = Geom:new {
                x = panel_x + math.floor(nose_cx - 3 * base_h / 2),
                y = panel_y - base_w + self.border,
                w = base_h,
                h = base_w,
            },
        }
    end
end

function SelectionPopup:buttonRect(b)
    return Geom:new { x = self.panel.x + b.dx, y = self.panel.y + b.dy, w = b.size, h = b.size }
end

function SelectionPopup:cellRect(c)
    return Geom:new { x = self.panel.x + c.dx, y = self.panel.y + c.dy, w = c.w, h = c.h }
end

-- What the marks cover, for refreshing
function SelectionPopup:marksRegion()
    local r = self.begin.rect:combine(self["end"].rect)
    for _index, box in ipairs(self.boxes) do
        r = r:combine(Geom:new { x = box.x, y = box.y, w = box.w, h = box.h + self.bar_h })
    end
    return r
end

-- Everything it draws
function SelectionPopup:region()
    return self:marksRegion():combine(self.panel):combine(self.pointer.rect)
end

function SelectionPopup:paintTo(bb, x, y)
    self:paintMarks(bb)
    -- The panel, unless a handle is being dragged: the dialogs' border and corners
    if self.drag then return end
    local panel, border = self.panel, self.border
    Draw.dialogFrame(bb, panel, border)
    -- The line across the middle
    Draw.fill(
        bb,
        panel.x + border,
        panel.y + math.floor((panel.h - 1) / 2),
        panel.w - 2 * border,
        1,
        Theme.BLACK
    )
    for _index, b in ipairs(self.buttons) do
        local icon = self.pressed == b and b.pressed or b.icon
        local w = Icons.widget(icon)
        if w then w:paintTo(bb, panel.x + b.dx, panel.y + b.dy) end
    end
    if self.trash then
        local t = self.trash
        local w = Icons.widget(self.pressed == t and t.pressed or t.icon)
        if w then w:paintTo(bb, panel.x + t.dx, panel.y + t.dy) end
    end
    for _index, cell in ipairs(self.cells) do
        Draw.swatch(
            bb,
            self:cellRect(cell),
            self.paint_color(cell.name),
            cell.name == self.current_color or self.pressed == cell
        )
    end
    -- The pointer, over the border
    if self.pointer.widget then
        self.pointer.widget:paintTo(bb, self.pointer.rect.x, self.pointer.rect.y)
    end
end

function SelectionPopup:show()
    UIManager:show(self, "ui", self:region())
end

function SelectionPopup:close()
    if self.closed then return end
    self.closed = true
    if self.drag then
        self.drag = nil
        A2.finish()
    end
    UIManager:close(self, "ui", self:region())
end

function SelectionPopup:dismiss()
    self:close()
    if self.on_dismiss then self.on_dismiss() end
    return true
end

function SelectionPopup:onClose()
    return self:dismiss()
end
function SelectionPopup:onHold(_args, ges)
    local which = self:handleUnder(ges.pos)
    if which then return self:startDrag(which, ges.pos) end
    return self:dismiss()
end

function SelectionPopup:onSwipe(_args, ges)
    if self.drag then return self:endDrag() end
    -- A quick flick of a handle
    local which = self:handleUnder(ges.pos)
    if which and ges.end_pos then
        self:startDrag(which, ges.pos)
        self:moveDrag(ges.end_pos)
        return self:endDrag()
    end
    return self:dismiss()
end

-- Dragging the handles -------------------------------------------------------------------

-- The handle a press picks up: within half its size of it, the beginning first
-- (TextSelectionElements.qml's isOnPointer)
function SelectionPopup:handleUnder(pos)
    if not self.on_drag then return end
    for _index, which in ipairs { "begin", "end" } do
        local handle_rect = self[which].rect
        if
            pos.x >= handle_rect.x - handle_rect.w / 2
            and pos.x <= handle_rect.x + 3 * handle_rect.w / 2
            and pos.y >= handle_rect.y - handle_rect.h / 2
            and pos.y <= handle_rect.y + 3 * handle_rect.h / 2
        then
            return which
        end
    end
end

-- A point in the text at one of the selection's ends: half a line up from its handle's
-- point, just inside the selection
local function textPoint(which, x, y, line_h)
    return { x = x + (which == "begin" and 1 or -1), y = math.floor(y - line_h / 2) }
end

function SelectionPopup:startDrag(which, pos)
    local other = which == "begin" and "end" or "begin"
    local other_point = self.points[other]
    self.drag = {
        which = which,
        start = { x = pos.x, y = pos.y },
        point = self.points[which],
        fixed = textPoint(other, other_point.x, other_point.y, other_point.line_h),
    }
    -- The panel goes at once; then A2 while the handle moves
    local panel = self.panel:combine(self.pointer.rect)
    UIManager:setDirty("all", function()
        return "ui", panel
    end)
    UIManager:forceRePaint()
    A2.begin()
    return true
end

function SelectionPopup:moveDrag(pos)
    local drag = self.drag
    if not drag then return true end
    local point_x = drag.point.x + pos.x - drag.start.x
    local point_y = drag.point.y + pos.y - drag.start.y
    local moving = textPoint(drag.which, point_x, point_y, drag.point.line_h)
    local start_point, end_point = moving, drag.fixed
    if drag.which == "end" then
        start_point, end_point = drag.fixed, moving
    end
    local before = self:marksRegion()
    local boxes = self.on_drag(start_point, end_point)
    if boxes and #boxes > 0 then self.boxes = boxes end
    -- The handle follows the finger; the other stays at its end
    self[drag.which] = self:placeHandle(drag.which, point_x, point_y)
    local after = self:marksRegion()
    UIManager:setDirty("all", function()
        return "a2", before:combine(after)
    end)
    return true
end

function SelectionPopup:endDrag()
    if not self.drag then return true end
    local before = self:marksRegion()
    self.drag = nil
    A2.finish()
    if self.on_drop then self.on_drop() end
    -- Settled on the selection, the panel back where it now goes
    self:layoutMarks()
    self:placePanel()
    self:layoutTargets()
    local after = self:region()
    UIManager:setDirty("all", function()
        return "ui", before:combine(after)
    end)
    return true
end

function SelectionPopup:onPan(_args, ges)
    if not self.drag then
        local which = self:handleUnder(ges.start_pos or ges.pos)
        if not which then return true end
        self:startDrag(which, ges.start_pos or ges.pos)
    end
    return self:moveDrag(ges.pos)
end

function SelectionPopup:onHoldPan(_args, ges)
    if not self.drag then return true end
    return self:moveDrag(ges.pos)
end

function SelectionPopup:onPanRelease(_args, ges)
    if self.drag and ges and ges.pos then self:moveDrag(ges.pos) end
    return self:endDrag()
end

function SelectionPopup:onHoldRelease(_args, ges)
    if self.drag and ges and ges.pos then self:moveDrag(ges.pos) end
    return self:endDrag()
end
function SelectionPopup:onSetDimensions()
    return self:dismiss()
end

-- A handle is left be, shows no press
function SelectionPopup:controlAt(pos)
    if self:handleUnder(pos) then return nil end
    return Overlay.controlAt(self, pos)
end

function SelectionPopup:onTap(args, ges)
    if self:handleUnder(ges.pos) then return true end
    return Overlay.onTap(self, args, ges)
end

-- What's left after the panel's buttons: a tap beside the panel dismisses, on it does nothing
function SelectionPopup:onTapElse(pos)
    if not pos:intersectWith(self.panel) then return self:dismiss() end
    return true
end

return SelectionPopup
