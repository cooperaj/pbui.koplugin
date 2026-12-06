--[[--
Note mode's screenshot area (NotesModeView.qml's snapshot handling, AdjustableRegion.qml,
Corner.qml): the box chosen with the camera tool, over the smaller page.

- Made: a press on the page starts it there and a drag sets the opposite corner
  (stretched either way). Let go smaller than the minimum (two corners, 2 x
  defaultCornerSize = dp(30), either way) it's grown to it, centred on what was dragged and
  kept on the page; a tap alone gives a third of the page's width by a tenth of its height
  there (setMinimalScreenshotArea).
- Drawn: a 1 px line along each edge and an L-shaped corner (dp(30) arms, dp(4) thick) at
  each, inside the area; while it's smaller than the minimum (being dragged out) the
  corners point outwards (Corner's states swapped). The firmware dims the page outside it
  (dimColor), which shows nowhere on the device's capture (screenshot-area: the page is
  the same grey in and out), so it isn't dimmed here.
- Changed: a corner dragged resizes it, down to the minimum, kept on the page; a drag
  inside moves it. Each corner answers in a box dp(30) around its point; the
  bottom-right first, as it lies on top in the QML.
- × ✓: a white box with a 1 px border, tts_close | a line 0.75 its height | done, hidden
  while dragging. Where it goes is setActionButtonsPosition: inside, centred, if the area
  holds it and a corner each side; else below, above, right or left of it, or at a
  diagonal, a corner's size away.

Positions are on the screen, kept relative to the page's box (bounds); the caller turns
them into the page's own (note mode's toPage).
]]

local Geom = require("ui/geometry")

local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local Snapshot = {}
Snapshot.__index = Snapshot

local CORNER = 30 -- defaultCornerSize (global_values.js), in dp
local CORNER_LINE = 4 -- defaultCornerLineThickness, in dp

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

--- A new area over bounds (the page's box on the screen), not yet shown.
function Snapshot.new(bounds)
    local self = setmetatable({ bounds = bounds }, Snapshot)
    self.s = dp(CORNER)
    self.t = math.max(1, dp(CORNER_LINE))
    self.min = 2 * self.s
    local cancel, apply = Icons.size("tts_close"), Icons.size("done")
    self.icon_cancel, self.icon_apply = cancel, apply
    self.box_w = 2 + cancel.w + 1 + apply.w
    self.box_h = 2 + math.max(cancel.h, apply.h)
    return self
end

-- The area as drawn, in bounds' coordinates: its corners in order whichever way it was
-- dragged
function Snapshot:localRect()
    local x1, x2 = math.min(self.x1, self.x2), math.max(self.x1, self.x2)
    local y1, y2 = math.min(self.y1, self.y2), math.max(self.y1, self.y2)
    return x1, y1, x2, y2
end

--- The area on the screen.
function Snapshot:rect()
    local x1, y1, x2, y2 = self:localRect()
    local b = self.bounds
    return Geom:new { x = b.x + x1, y = b.y + y1, w = x2 - x1, h = y2 - y1 }
end

-- At least the minimum both ways (AdjustableRegion's greaterThanMinimal)
function Snapshot:bigEnough()
    local x1, y1, x2, y2 = self:localRect()
    return x2 - x1 >= self.min and y2 - y1 >= self.min
end

--- What the area covers on the screen, its corners' boxes and × ✓ included: to redraw.
function Snapshot:extent()
    local r = self:rect()
    local s = self.s
    local e = Geom:new { x = r.x - s, y = r.y - s, w = r.w + 2 * s, h = r.h + 2 * s }
    if self.box and not self.dragging then e = e:combine(self.box) end
    return e
end

-- Making it ---------------------------------------------------------------------------------

--- Starts the area at pos (on the screen), its other corner dragged from there.
function Snapshot:start(pos)
    local b = self.bounds
    self.x1 = clamp(pos.x - b.x, 0, b.w)
    self.y1 = clamp(pos.y - b.y, 0, b.h)
    self.x2, self.y2 = self.x1, self.y1
    self.drag = { kind = "new" }
    self.dragging = true
end

-- setMinimalScreenshotArea: grown to the minimum, centred on what was dragged, on the page
function Snapshot:grow()
    local b = self.bounds
    local W, H = b.w, b.h
    local x1, y1, x2, y2 = self:localRect()
    local sel_w, sel_h = x2 - x1, y2 - y1
    if sel_w >= self.min and sel_h >= self.min then return end
    local w = math.max(self.min, sel_w > 0 and sel_w or math.floor((H < W and H or W) / 3 + 0.5))
    local h = math.max(self.min, sel_h > 0 and sel_h or math.floor((H > W and H or W) / 10 + 0.5))
    local x = math.floor(clamp(x1 + sel_w / 2 - w / 2, 0, W - w))
    local y = math.floor(clamp(y1 + sel_h / 2 - h / 2, 0, H - h))
    self.x1, self.y1, self.x2, self.y2 = x, y, x + w, y + h
end

--- The area set to rect (on the screen), kept on the page and grown to the minimum if it's
--- less, × ✓ placed: an existing screenshot's area, up again for an edit.
function Snapshot:setRect(rect)
    local b = self.bounds
    local w, h = math.min(rect.w, b.w), math.min(rect.h, b.h)
    self.x1 = clamp(rect.x - b.x, 0, b.w - w)
    self.y1 = clamp(rect.y - b.y, 0, b.h - h)
    self.x2, self.y2 = self.x1 + w, self.y1 + h
    self.drag = { kind = "new" }
    self:drop()
end

-- Changing it -------------------------------------------------------------------------------

-- The corners, the one on top first, each with the ends of the area it moves
local CORNERS = {
    { id = "br", x = "x2", y = "y2" },
    { id = "bl", x = "x1", y = "y2" },
    { id = "tr", x = "x2", y = "y1" },
    { id = "tl", x = "x1", y = "y1" },
}

--- What's at pos (on the screen): "cancel" or "apply" (× ✓), a corner ("br", "bl",
--- "tr", "tl"), "inside", or nil.
function Snapshot:hit(pos)
    local box = self.box
    if box and not self.dragging and pos:intersectWith(box) then
        return pos.x < self.split and "cancel" or "apply"
    end
    local b, s = self.bounds, self.s
    local px, py = pos.x - b.x, pos.y - b.y
    for _index, c in ipairs(CORNERS) do
        local cx, cy = self[c.x], self[c.y]
        if px >= cx - s and px < cx + s and py >= cy - s and py < cy + s then return c.id end
    end
    local x1, y1, x2, y2 = self:localRect()
    if px >= x1 and px < x2 and py >= y1 and py < y2 then return "inside" end
end

--- Starts dragging what's at pos ("inside" or a corner, from hit), the box hidden.
function Snapshot:grab(kind, pos)
    self.drag = {
        kind = kind,
        start = { x = pos.x, y = pos.y },
        x1 = self.x1,
        y1 = self.y1,
        x2 = self.x2,
        y2 = self.y2,
    }
    self.dragging = true
end

--- The drag followed to pos (on the screen).
function Snapshot:move(pos)
    local d = self.drag
    if not d then return end
    local b, min = self.bounds, self.min
    if d.kind == "new" then
        self.x2 = clamp(pos.x - b.x, 0, b.w)
        self.y2 = clamp(pos.y - b.y, 0, b.h)
        return
    end
    local dx, dy = pos.x - d.start.x, pos.y - d.start.y
    if d.kind == "inside" then
        local w, h = d.x2 - d.x1, d.y2 - d.y1
        self.x1 = clamp(d.x1 + dx, 0, b.w - w)
        self.y1 = clamp(d.y1 + dy, 0, b.h - h)
        self.x2, self.y2 = self.x1 + w, self.y1 + h
        return
    end
    -- A corner: its two ends follow, kept the minimum from the others and on the page
    local k = d.kind
    if k == "tl" or k == "bl" then
        self.x1 = clamp(d.x1 + dx, 0, self.x2 - min)
    else
        self.x2 = clamp(d.x2 + dx, self.x1 + min, b.w)
    end
    if k == "tl" or k == "tr" then
        self.y1 = clamp(d.y1 + dy, 0, self.y2 - min)
    else
        self.y2 = clamp(d.y2 + dy, self.y1 + min, b.h)
    end
end

--- Lets go: the area in order and at least the minimum, × ✓ placed.
function Snapshot:drop()
    if self.drag and self.drag.kind == "new" then self:grow() end
    self.x1, self.y1, self.x2, self.y2 = self:localRect()
    self.drag = nil
    self.dragging = false
    self:placeBox()
end

-- × ✓ ----------------------------------------------------------------------------------------

-- setActionButtonsPosition: the state's name, then the box's place (bounds' coordinates)
function Snapshot:boxState()
    local b = self.bounds
    local x1, y1, x2, y2 = self.x1, self.y1, self.x2, self.y2
    local w, h = x2 - x1, y2 - y1
    local bw, bh, s = self.box_w, self.box_h, self.s
    if w > bw + 2 * s and h > bh + 2 * s then return "inside" end
    local top, bottom, left, right = y1, b.h - y2, x1, b.w - x2
    local min_y, min_x = s + bh, s + bw
    local half_w, half_h = w / 2, h / 2
    if right > bw / 2 - half_w and left > bw / 2 - half_w then
        if bottom > min_y then
            return "down"
        elseif top > min_y then
            return "up"
        elseif right > min_x then
            return "right"
        elseif left > min_x then
            return "left"
        end
    elseif bottom > bh / 2 - half_h and top > bh / 2 - half_h then
        if right > min_x then
            return "right"
        elseif left > min_x then
            return "left"
        end
    elseif top > bh / 2 - half_h then
        if right > min_x then
            return "up-right"
        elseif left > min_x then
            return "up-left"
        end
    else
        if right > min_x then
            return "down-right"
        elseif left > min_x then
            return "down-left"
        end
    end
    return "inside"
end

function Snapshot:placeBox()
    local b = self.bounds
    local x1, y1, x2, y2 = self.x1, self.y1, self.x2, self.y2
    local bw, bh, s = self.box_w, self.box_h, self.s
    local state = self:boxState()
    local cx, cy = (x1 + x2 - bw) / 2, (y1 + y2 - bh) / 2
    local above, below = y1 - s - bh, y2 + s
    local before, after = x1 - s - bw, x2 + s
    local x, y = cx, cy
    if state == "up" then
        y = above
    elseif state == "down" then
        y = below
    elseif state == "left" then
        x = before
    elseif state == "right" then
        x = after
    elseif state == "up-right" then
        x, y = after, above
    elseif state == "up-left" then
        x, y = before, above
    elseif state == "down-left" then
        x, y = before, below
    elseif state == "down-right" then
        x, y = after, below
    end
    self.box_state = state
    self.box = Geom:new { x = b.x + math.floor(x), y = b.y + math.floor(y), w = bw, h = bh }
    -- The line between the two buttons, the edge between their taps
    self.split = self.box.x + 1 + self.icon_cancel.w
end

-- Drawing ------------------------------------------------------------------------------------

-- An L-shaped corner at (cx, cy), its arms going right or left (dx 1 or -1) and down or up
-- (dy), its outer edges on the point (Corner.qml)
local function corner(bb, cx, cy, dx, dy, s, t)
    local hx = dx > 0 and cx or cx - s
    local vx = dx > 0 and cx or cx - t
    local hy = dy > 0 and cy or cy - t
    local vy = dy > 0 and cy or cy - s
    Draw.fill(bb, hx, hy, s, t, Theme.BLACK)
    Draw.fill(bb, vx, vy, t, s, Theme.BLACK)
end

--- Draws the area on bb (the screen), and × ✓ unless it's being dragged; pressed
--- ("cancel" or "apply") shows that one pressed.
function Snapshot:paint(bb, pressed)
    local r = self:rect()
    local s, t = self.s, self.t
    local x2, y2 = r.x + r.w, r.y + r.h
    -- The edges: on the corners' outer edges
    Draw.fill(bb, r.x, r.y, r.w, 1, Theme.BLACK)
    Draw.fill(bb, r.x, y2 - 1, r.w, 1, Theme.BLACK)
    Draw.fill(bb, r.x, r.y, 1, r.h, Theme.BLACK)
    Draw.fill(bb, x2 - 1, r.y, 1, r.h, Theme.BLACK)
    -- The corners, pointing in; outwards while it's smaller than the minimum
    local i = self:bigEnough() and 1 or -1
    corner(bb, r.x, r.y, i, i, s, t)
    corner(bb, x2, r.y, -i, i, s, t)
    corner(bb, r.x, y2, i, -i, s, t)
    corner(bb, x2, y2, -i, -i, s, t)
    if self.dragging or not self.box then return end
    local box = self.box
    Draw.fill(bb, box.x, box.y, box.w, box.h, Theme.BLACK)
    Draw.fill(bb, box.x + 1, box.y + 1, box.w - 2, box.h - 2, Theme.WHITE)
    local inner_h = box.h - 2
    local cancel = Geom:new { x = box.x + 1, y = box.y + 1, w = self.icon_cancel.w, h = inner_h }
    local apply = Geom:new { x = self.split + 1, y = box.y + 1, w = self.icon_apply.w, h = inner_h }
    Draw.icon(bb, pressed == "cancel" and "tts_close_inv" or "tts_close", cancel)
    Draw.icon(bb, pressed == "apply" and "done_inv" or "done", apply)
    local line_h = math.floor(0.75 * self.icon_cancel.h + 0.5)
    Draw.fill(
        bb,
        self.split,
        box.y + 1 + math.floor((inner_h - line_h) / 2),
        1,
        line_h,
        Theme.BLACK
    )
end

--- The rect of × or ✓ on the screen, for its pressed look.
function Snapshot:buttonRect(which)
    local box = self.box
    if which == "cancel" then
        return Geom:new { x = box.x, y = box.y, w = self.split - box.x, h = box.h }
    end
    return Geom:new { x = self.split, y = box.y, w = box.x + box.w - self.split, h = box.h }
end

return Snapshot
