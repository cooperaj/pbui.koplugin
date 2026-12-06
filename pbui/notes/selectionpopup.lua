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
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = sw, h = sh }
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
    local p = self.panel
    local function target(c, rect, hit, ...)
        local args = { ... }
        return {
            id = c,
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
    for i, b in ipairs(self.buttons) do
        local x0 = i == 1 and p.x
            or p.x + math.floor((self.buttons[i - 1].dx + self.buttons[i - 1].size + b.dx) / 2)
        local nb = self.buttons[i + 1]
        local x1 = nb and p.x + math.floor((b.dx + b.size + nb.dx) / 2) or p.x + p.w
        add(
            target(
                b,
                self:buttonRect(b),
                Geom:new { x = x0, y = p.y, w = x1 - x0, h = math.floor(p.h / 2) },
                b.action
            )
        )
    end
    for _i, c in ipairs(self.cells) do
        local r = self:cellRect(c)
        add(target(c, r, nil, "color", c.name))
    end
    if self.trash then
        local t = self.trash
        local r = Geom:new { x = p.x + t.dx, y = p.y + t.dy, w = t.size, h = t.size }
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

local function handleAt(px, py, state)
    local s = HANDLE_STATES[state]
    local widget = Icons.turnedWidget("social_highlighter_first", s.turn, s.mirror)
    local size = widget and widget:getSize() or { w = dp(24), h = dp(39) }
    local x, y
    if s.mirror == (s.turn == 2) then -- TopRight, BottomRight: to the point's left
        x = px - size.w
    else
        x = px
    end
    y = s.turn == 2 and py or py - size.h
    return {
        widget = widget,
        state = state,
        rect = Geom:new { x = x, y = y, w = size.w, h = size.h },
    }
end

-- A handle at its point, facing as SelectionElements' setHighlighterBegin/End would have it
function SelectionPopup:placeHandle(which, px, py)
    local sw, sh = self.dimen.w, self.dimen.h
    local hs = Icons.size("social_highlighter_first", dp(24), dp(39))
    local hw, hh = hs.w, hs.h
    local low = py >= sh - 2 * hh
    if which == "begin" then
        if px < hw then return handleAt(px, py, low and "BottomLeft" or "TopLeft") end
        return handleAt(px, py, low and "BottomRight" or "TopRight")
    end
    if px > sw - hw then return handleAt(px, py, low and "BottomRight" or "TopRight") end
    return handleAt(px, py, low and "BottomLeft" or "TopLeft")
end

function SelectionPopup:layoutMarks()
    local first, last = self.boxes[1], self.boxes[#self.boxes]
    self.bar_h = math.max(1, dp(BAR))
    -- The beginning: the first box's bottom left; the end: the last box's bottom right
    self.points = {
        begin = { x = first.x, y = first.y + first.h, line_h = first.h },
        ["end"] = { x = last.x + last.w, y = last.y + last.h, line_h = last.h },
    }
    for _, which in ipairs { "begin", "end" } do
        local pt = self.points[which]
        self[which] = self:placeHandle(which, pt.x, pt.y)
    end
    self.line_h = first.h
end

--- The marks alone, for a selection being made (no panel): see selection.lua
function SelectionPopup.marks(boxes)
    local m = setmetatable({
        boxes = boxes,
        dimen = Geom:new { x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() },
    }, { __index = SelectionPopup })
    m:layoutMarks()
    return m
end

-- The marks: a bar under each line, and the handles
function SelectionPopup:paintMarks(bb)
    for _, box in ipairs(self.boxes) do
        Draw.fill(bb, box.x, box.y + box.h, box.w, self.bar_h, Theme.BLACK)
    end
    for _, h in ipairs { self.begin, self["end"] } do
        if h.widget then h.widget:paintTo(bb, h.rect.x, h.rect.y) end
    end
end

-- The panel ------------------------------------------------------------------------------

function SelectionPopup:layoutPanel()
    local border = dp(BORDER)
    self.border = border
    local ph = dp(163)
    ph = ph + ph % 2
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
    local n = #self.buttons
    local side_margin = dp(21.33)
    local btns_w = n * icon
    local top_w = btns_w + side_margin * (n + 1)
    -- The palette (ColorPalette.qml): cells around each circle
    local btn = dp(50.13)
    local cell_w, cell_h = btn + 2 * dp(10.66), btn + 2 * dp(8.53)
    local pal_w = #self.colors * cell_w
    local gap = dp(10.66)
    -- The bin, for a highlight that may be deleted from here
    local has_trash = self.existing and self.deletable ~= false
    local bottom_w = pal_w + (has_trash and icon + gap or 0)
    local pw = (top_w > bottom_w and top_w or bottom_w + 3 * gap) + 2 * border
    pw = math.min(pw, self.dimen.w - 2 * dp(8))
    self.pw, self.ph = pw, ph
    -- Offsets inside the panel
    local btn_margin = (pw - btns_w - 2 * border) / (n + 1)
    local top_margin = math.floor((ph / 2 + border - icon) / 2)
    for i, b in ipairs(self.buttons) do
        b.dx = math.floor(border + i * btn_margin + (i - 1) * icon)
        b.dy = top_margin
        b.size = icon
    end
    local part_margin = (pw - bottom_w - 2 * border) / (2 + (has_trash and 1 or 0))
    local pal_x = math.floor(part_margin + border)
    local pal_y = ph - math.floor((ph / 2 + border - cell_h) / 2) - cell_h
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
    local sw, sh = self.dimen.w, self.dimen.h
    local ph, pw = self.ph, self.pw
    local b, e = self.begin.rect, self["end"].rect
    local line_h = self.line_h
    -- The pointer below the panel reaches its length less the border past the panel's
    -- bottom: the panel goes that much higher, so its tip ends at the word's top, as on the
    -- firmware (the `highlight-hold` capture), rather than over it (on the device the
    -- pointer's transparent corners come out white, and hid the top of a highlight)
    local base = Icons.size("context_menu_pointer", dp(12), dp(17))
    local reach = base.w - self.border
    local state, centered = "Bottom", false
    local center_y = b.y
    local y_shift = -ph - line_h - reach
    if center_y < ph + line_h + reach then
        state = "Top"
        y_shift = e.h + dp(10.67)
        center_y = e.y
        if center_y > sh - 4 * ph / 3 - line_h then
            state, y_shift, centered = "Bottom", -ph, true
            center_y = (b.y + e.y) / 2
        end
    elseif center_y > sh - ph - line_h then
        center_y = (b.y + e.y) / 2
    end
    center_y = math.floor(center_y)
    center_y = center_y + center_y % 2
    local center_x = (b.x + b.w + e.x) / 2
    if b.y ~= e.y then
        if state == "Top" then
            center_x = e.x / 2
        elseif centered then
            center_x = sw / 2
        else
            center_x = (sw + b.x + b.w) / 2
        end
    end
    local panel_cx = math.max(pw / 2 + dp(8), math.min(sw - pw / 2 - dp(8), center_x))
    local px = math.floor(panel_cx - pw / 2)
    local py = math.max(0, math.min(sh - ph, center_y + y_shift))
    self.panel = Geom:new { x = px, y = py, w = pw, h = ph }
    self.state = state
    -- The pointer: context_menu_pointer turned to point down (or up), placed as the QML's
    -- rotation about a corner leaves it
    local nose_cx = math.max(dp(36), math.min(pw - dp(36), center_x - px))
    local iw, ih = base.w, base.h
    if state == "Bottom" then
        self.pointer = {
            widget = Icons.turnedWidget("context_menu_pointer", 3),
            rect = Geom:new {
                x = px + math.floor(nose_cx - ih / 2 - (ih - iw)),
                y = py + ph - self.border,
                w = ih,
                h = iw,
            },
        }
    else
        self.pointer = {
            widget = Icons.turnedWidget("context_menu_pointer", 1),
            rect = Geom:new {
                x = px + math.floor(nose_cx - 3 * ih / 2),
                y = py - iw + self.border,
                w = ih,
                h = iw,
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
    for _, box in ipairs(self.boxes) do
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
    local p, border = self.panel, self.border
    Draw.dialogFrame(bb, p, border)
    -- The line across the middle
    Draw.fill(bb, p.x + border, p.y + math.floor((p.h - 1) / 2), p.w - 2 * border, 1, Theme.BLACK)
    for _, b in ipairs(self.buttons) do
        local icon = self.pressed == b and b.pressed or b.icon
        local w = Icons.widget(icon)
        if w then w:paintTo(bb, p.x + b.dx, p.y + b.dy) end
    end
    if self.trash then
        local t = self.trash
        local w = Icons.widget(self.pressed == t and t.pressed or t.icon)
        if w then w:paintTo(bb, p.x + t.dx, p.y + t.dy) end
    end
    for _, c in ipairs(self.cells) do
        Draw.swatch(
            bb,
            self:cellRect(c),
            self.paint_color(c.name),
            c.name == self.current_color or self.pressed == c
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
function SelectionPopup:onHold(_, ges)
    local which = self:handleUnder(ges.pos)
    if which then return self:startDrag(which, ges.pos) end
    return self:dismiss()
end

function SelectionPopup:onSwipe(_, ges)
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
    for _, which in ipairs { "begin", "end" } do
        local r = self[which].rect
        if
            pos.x >= r.x - r.w / 2
            and pos.x <= r.x + 3 * r.w / 2
            and pos.y >= r.y - r.h / 2
            and pos.y <= r.y + 3 * r.h / 2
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
    local o = self.points[other]
    self.drag = {
        which = which,
        start = { x = pos.x, y = pos.y },
        point = self.points[which],
        fixed = textPoint(other, o.x, o.y, o.line_h),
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
    local d = self.drag
    if not d then return true end
    local px = d.point.x + pos.x - d.start.x
    local py = d.point.y + pos.y - d.start.y
    local moving = textPoint(d.which, px, py, d.point.line_h)
    local p0, p1 = moving, d.fixed
    if d.which == "end" then
        p0, p1 = d.fixed, moving
    end
    local before = self:marksRegion()
    local boxes = self.on_drag(p0, p1)
    if boxes and #boxes > 0 then self.boxes = boxes end
    -- The handle follows the finger; the other stays at its end
    self[d.which] = self:placeHandle(d.which, px, py)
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

function SelectionPopup:onPan(_, ges)
    if not self.drag then
        local which = self:handleUnder(ges.start_pos or ges.pos)
        if not which then return true end
        self:startDrag(which, ges.start_pos or ges.pos)
    end
    return self:moveDrag(ges.pos)
end

function SelectionPopup:onHoldPan(_, ges)
    if not self.drag then return true end
    return self:moveDrag(ges.pos)
end

function SelectionPopup:onPanRelease(_, ges)
    if self.drag and ges and ges.pos then self:moveDrag(ges.pos) end
    return self:endDrag()
end

function SelectionPopup:onHoldRelease(_, ges)
    if self.drag and ges and ges.pos then self:moveDrag(ges.pos) end
    return self:endDrag()
end
function SelectionPopup:onSetDimensions()
    return self:dismiss()
end

-- The pressed look, drawn fast, then the action
function SelectionPopup:pressAction(what, rect, ...)
    local args = { ... }
    return self:press(what, rect, function()
        self:close()
        self.on_action(unpack(args))
    end)
end

-- A handle is left be, shows no press
function SelectionPopup:controlAt(pos)
    if self:handleUnder(pos) then return nil end
    return Overlay.controlAt(self, pos)
end

function SelectionPopup:onTap(_, ges)
    if self:handleUnder(ges.pos) then return true end
    return Overlay.onTap(self, _, ges)
end

-- What's left after the panel's buttons: a tap beside the panel dismisses, on it does nothing
function SelectionPopup:onTapElse(pos)
    if not pos:intersectWith(self.panel) then return self:dismiss() end
    return true
end

return SelectionPopup
