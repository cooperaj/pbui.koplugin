--[[--
The firmware's popup for selected text (TextSelectionColorPanel.qml), with the selection's
marks (TextSelectionElements.qml): a bar under the selected text and a handle hanging from
each end, and the panel above the selection pointing at it, or below when there's no room.

The panel's top row is comment, ··· (in place of the firmware's pen: KOReader's own
highlight menu, with what the firmware's popup hasn't got), web search and dictionary;
under a line, the four highlight colours with the current one ringed, and for an existing
highlight a bin.

Measured against the Era Color's captures (selection, highlight-hold): the panel 688 px
wide (840 with the bin) and 356 high, the colours' cells 155 px apart, the selection's bar
8 px under the text.

The handles don't move yet: they show the selection's ends, as the firmware's do.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Icons = require("pbui/icons")
local Theme = require("pbui/theme")

local dp = Theme.dp

local SelectionPopup = InputContainer:extend{
    name = "pbui_selection_popup",
    -- The selection's boxes on the screen, in reading order
    boxes = nil,
    -- For an existing highlight: there's a bin, and the comment icon shows if it has a note
    existing = false,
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
}

local BORDER = 4.32           -- defaultDialogBorderThickness, in dp
local BAR = 8                 -- the bar under the selection, px on the Era Color

function SelectionPopup:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    -- The colour circles get InkView's colour boost (see Contents:layout)
    self.dithered = true
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self:layoutMarks()
    self:layoutPanel()
    self:placePanel()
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
    return { widget = widget, state = state, rect = Geom:new{ x = x, y = y, w = size.w, h = size.h } }
end

function SelectionPopup:layoutMarks()
    local sw, sh = self.dimen.w, self.dimen.h
    local first, last = self.boxes[1], self.boxes[#self.boxes]
    self.bar_h = math.max(1, math.floor(BAR * Theme.dp_scale / 2.175 + 0.5))
    local hs = Icons.widget("social_highlighter_first")
    local hw, hh = hs and hs:getSize().w or dp(24), hs and hs:getSize().h or dp(39)
    -- The beginning: the first box's bottom left; the end: the last box's bottom right
    local bx, by = first.x, first.y + first.h
    local ex, ey = last.x + last.w, last.y + last.h
    local low = function(y) return y >= sh - 2 * hh end
    if bx < hw then
        self.begin = handleAt(bx, by, low(by) and "BottomLeft" or "TopLeft")
    else
        self.begin = handleAt(bx, by, low(by) and "BottomRight" or "TopRight")
    end
    if ex > sw - hw then
        self["end"] = handleAt(ex, ey, low(ey) and "BottomRight" or "TopRight")
    else
        self["end"] = handleAt(ex, ey, low(ey) and "BottomLeft" or "TopLeft")
    end
    self.line_h = first.h
end

-- The panel ------------------------------------------------------------------------------

function SelectionPopup:layoutPanel()
    local border = dp(BORDER)
    self.border = border
    local ph = dp(163)
    ph = ph + ph % 2
    local icon = Theme.icon_size
    self.buttons = {
        { action = "comment", icon = self.has_note and "edit_comment" or "comment",
          pressed = self.has_note and "edit_comment_inv" or "comment_inv" },
        { action = "more", icon = "more", pressed = "more_inv" },
        { action = "web", icon = "social_google", pressed = "social_google_f" },
        { action = "dictionary", icon = "desktop_app_dictionary", pressed = "desktop_app_dictionary_f" },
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
    local bottom_w = pal_w + (self.existing and icon + gap or 0)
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
    local part_margin = (pw - bottom_w - 2 * border) / (2 + (self.existing and 1 or 0))
    local pal_x = math.floor(part_margin + border)
    local pal_y = ph - math.floor((ph / 2 + border - cell_h) / 2) - cell_h
    self.cells = {}
    for i, name in ipairs(self.colors) do
        self.cells[i] = { name = name, dx = pal_x + math.floor((i - 1) * cell_w), dy = pal_y,
                          w = math.floor(cell_w), h = math.floor(cell_h) }
    end
    if self.existing then
        self.trash = { action = "delete", icon = "trash", pressed = "ps_trash_inv", size = icon,
                       dx = math.floor(pal_x + pal_w + gap), dy = math.floor(pal_y + (cell_h - icon) / 2) }
    end
    self.circle_r, self.ring_r = dp(18.13), dp(22.13)
    self.ring_w = math.max(1, dp(1.6))
end

-- Where the panel goes (TextSelectionElements.qml's setSelectionPanel, TextSelectionView.qml's
-- centerChanged)
function SelectionPopup:placePanel()
    local sw, sh = self.dimen.w, self.dimen.h
    local ph, pw = self.ph, self.pw
    local b, e = self.begin.rect, self["end"].rect
    local line_h = self.line_h
    local state, centered = "Bottom", false
    local center_y = b.y
    local y_shift = -ph - line_h
    if center_y < ph + line_h then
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
    self.panel = Geom:new{ x = px, y = py, w = pw, h = ph }
    self.state = state
    -- The pointer: context_menu_pointer turned to point down (or up), placed as the QML's
    -- rotation about a corner leaves it
    local nose_cx = math.max(dp(36), math.min(pw - dp(36), center_x - px))
    local base = Icons.widget("context_menu_pointer")
    local iw, ih = base and base:getSize().w or dp(12), base and base:getSize().h or dp(17)
    if state == "Bottom" then
        self.pointer = { widget = Icons.turnedWidget("context_menu_pointer", 3),
            rect = Geom:new{ x = px + math.floor(nose_cx - ih / 2 - (ih - iw)), y = py + ph - self.border, w = ih, h = iw } }
    else
        self.pointer = { widget = Icons.turnedWidget("context_menu_pointer", 1),
            rect = Geom:new{ x = px + math.floor(nose_cx - 3 * ih / 2), y = py - iw + self.border, w = ih, h = iw } }
    end
end

function SelectionPopup:buttonRect(b)
    return Geom:new{ x = self.panel.x + b.dx, y = self.panel.y + b.dy, w = b.size, h = b.size }
end

function SelectionPopup:cellRect(c)
    return Geom:new{ x = self.panel.x + c.dx, y = self.panel.y + c.dy, w = c.w, h = c.h }
end

-- Everything it draws, for refreshing
function SelectionPopup:region()
    local r = self.panel:combine(self.pointer.rect):combine(self.begin.rect):combine(self["end"].rect)
    for _, box in ipairs(self.boxes) do
        r = r:combine(Geom:new{ x = box.x, y = box.y, w = box.w, h = box.h + self.bar_h })
    end
    return r
end

-- Painting -------------------------------------------------------------------------------

function SelectionPopup:paintTo(bb, x, y)
    -- The marks: a bar under each line, and the handles
    for _, box in ipairs(self.boxes) do
        bb:paintRect(box.x, box.y + box.h, box.w, self.bar_h, Theme.BLACK)
    end
    for _, h in ipairs({ self.begin, self["end"] }) do
        if h.widget then h.widget:paintTo(bb, h.rect.x, h.rect.y) end
    end
    -- The panel: the dialogs' border and corners
    local p, border = self.panel, self.border
    local radius = math.floor(dp(5.3) + border / 2)
    bb:paintRoundedRect(p.x, p.y, p.w, p.h, Theme.BLACK, radius)
    bb:paintRoundedRect(p.x + border, p.y + border, p.w - 2 * border, p.h - 2 * border, Theme.WHITE, math.max(0, radius - border))
    -- The line across the middle
    bb:paintRect(p.x + border, p.y + math.floor((p.h - 1) / 2), p.w - 2 * border, 1, Theme.BLACK)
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
    -- The colours, the current one ringed
    for _, c in ipairs(self.cells) do
        local r = self:cellRect(c)
        local cx, cy = r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)
        if c.name == self.current_color or self.pressed == c then
            bb:paintCircle(cx, cy, self.ring_r, Theme.BLACK)
            bb:paintCircle(cx, cy, self.ring_r - self.ring_w, Theme.WHITE)
        end
        bb:paintCircle(cx, cy, self.circle_r, self.paint_color(c.name))
    end
    -- The pointer, over the border
    if self.pointer.widget then
        self.pointer.widget:paintTo(bb, self.pointer.rect.x, self.pointer.rect.y)
    end
end

-- Showing and closing --------------------------------------------------------------------

function SelectionPopup:show()
    UIManager:show(self, "ui", self:region())
end

function SelectionPopup:close()
    if self.closed then return end
    self.closed = true
    UIManager:close(self, "ui", self:region())
end

function SelectionPopup:dismiss()
    self:close()
    if self.on_dismiss then self.on_dismiss() end
    return true
end

function SelectionPopup:onClose() return self:dismiss() end
function SelectionPopup:onHold() return self:dismiss() end
function SelectionPopup:onSwipe() return self:dismiss() end
function SelectionPopup:onSetDimensions() return self:dismiss() end

local function inside(pos, r)
    return pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

-- The pressed look, drawn fast, then the action
function SelectionPopup:press(what, rect, ...)
    local args = { ... }
    self.pressed = what
    UIManager:setDirty(self, function() return "fast", rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        self.pressed = nil
        self:close()
        self.on_action(unpack(args))
    end)
    return true
end

function SelectionPopup:onTap(_, ges)
    local pos = ges.pos
    if not inside(pos, self.panel) then return self:dismiss() end
    -- Buttons answer across their share of the row
    local p = self.panel
    for i, b in ipairs(self.buttons) do
        local x0 = i == 1 and p.x or p.x + math.floor((self.buttons[i - 1].dx + self.buttons[i - 1].size + b.dx) / 2)
        local nb = self.buttons[i + 1]
        local x1 = nb and p.x + math.floor((b.dx + b.size + nb.dx) / 2) or p.x + p.w
        if inside(pos, Geom:new{ x = x0, y = p.y, w = x1 - x0, h = math.floor(p.h / 2) }) then
            return self:press(b, self:buttonRect(b), b.action)
        end
    end
    for _, c in ipairs(self.cells) do
        local r = self:cellRect(c)
        if inside(pos, r) then return self:press(c, r, "color", c.name) end
    end
    if self.trash then
        local t = self.trash
        local r = Geom:new{ x = p.x + t.dx, y = p.y + t.dy, w = t.size, h = t.size }
        if inside(pos, r) then return self:press(t, r, "delete") end
    end
    return true
end

return SelectionPopup
