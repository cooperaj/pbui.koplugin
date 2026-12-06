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

local SnapArea = {}
SnapArea.__index = SnapArea

local CORNER = 30 -- defaultCornerSize (global_values.js), in dp
local CORNER_LINE = 4 -- defaultCornerLineThickness, in dp

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

--- A new area over bounds (the page's box on the screen), not yet shown.
function SnapArea.new(bounds)
    local self = setmetatable({ bounds = bounds }, SnapArea)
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
function SnapArea:localRect()
    local x1, x2 = math.min(self.x1, self.x2), math.max(self.x1, self.x2)
    local y1, y2 = math.min(self.y1, self.y2), math.max(self.y1, self.y2)
    return x1, y1, x2, y2
end

--- The area on the screen.
function SnapArea:rect()
    local x1, y1, x2, y2 = self:localRect()
    local bounds = self.bounds
    return Geom:new { x = bounds.x + x1, y = bounds.y + y1, w = x2 - x1, h = y2 - y1 }
end

-- At least the minimum both ways (AdjustableRegion's greaterThanMinimal)
function SnapArea:bigEnough()
    local x1, y1, x2, y2 = self:localRect()
    return x2 - x1 >= self.min and y2 - y1 >= self.min
end

--- What the area covers on the screen, its corners' boxes and × ✓ included: to redraw.
function SnapArea:extent()
    local rect = self:rect()
    local arm = self.s
    local extent_rect =
        Geom:new { x = rect.x - arm, y = rect.y - arm, w = rect.w + 2 * arm, h = rect.h + 2 * arm }
    if self.box and not self.dragging then extent_rect = extent_rect:combine(self.box) end
    return extent_rect
end

-- Making it ---------------------------------------------------------------------------------

--- Starts the area at pos (on the screen), its other corner dragged from there.
function SnapArea:start(pos)
    local bounds = self.bounds
    self.x1 = clamp(pos.x - bounds.x, 0, bounds.w)
    self.y1 = clamp(pos.y - bounds.y, 0, bounds.h)
    self.x2, self.y2 = self.x1, self.y1
    self.drag = { kind = "new" }
    self.dragging = true
end

-- setMinimalScreenshotArea: grown to the minimum, centred on what was dragged, on the page
function SnapArea:grow()
    local bounds = self.bounds
    local bounds_w, bounds_h = bounds.w, bounds.h
    local x1, y1, x2, y2 = self:localRect()
    local sel_w, sel_h = x2 - x1, y2 - y1
    if sel_w >= self.min and sel_h >= self.min then return end
    local w = math.max(
        self.min,
        sel_w > 0 and sel_w or math.floor((bounds_h < bounds_w and bounds_h or bounds_w) / 3 + 0.5)
    )
    local h = math.max(
        self.min,
        sel_h > 0 and sel_h or math.floor((bounds_h > bounds_w and bounds_h or bounds_w) / 10 + 0.5)
    )
    local x = math.floor(clamp(x1 + sel_w / 2 - w / 2, 0, bounds_w - w))
    local y = math.floor(clamp(y1 + sel_h / 2 - h / 2, 0, bounds_h - h))
    self.x1, self.y1, self.x2, self.y2 = x, y, x + w, y + h
end

--- The area set to rect (on the screen), kept on the page and grown to the minimum if it's
--- less, × ✓ placed: an existing screenshot's area, up again for an edit.
function SnapArea:setRect(rect)
    local bounds = self.bounds
    local w, h = math.min(rect.w, bounds.w), math.min(rect.h, bounds.h)
    self.x1 = clamp(rect.x - bounds.x, 0, bounds.w - w)
    self.y1 = clamp(rect.y - bounds.y, 0, bounds.h - h)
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
function SnapArea:hit(pos)
    local box = self.box
    if box and not self.dragging and pos:intersectWith(box) then
        return pos.x < self.split and "cancel" or "apply"
    end
    local bounds, arm = self.bounds, self.s
    local point_x, point_y = pos.x - bounds.x, pos.y - bounds.y
    for _index, corner in ipairs(CORNERS) do
        local corner_x, corner_y = self[corner.x], self[corner.y]
        if
            point_x >= corner_x - arm
            and point_x < corner_x + arm
            and point_y >= corner_y - arm
            and point_y < corner_y + arm
        then
            return corner.id
        end
    end
    local x1, y1, x2, y2 = self:localRect()
    if point_x >= x1 and point_x < x2 and point_y >= y1 and point_y < y2 then return "inside" end
end

--- Starts dragging what's at pos ("inside" or a corner, from hit), the box hidden.
function SnapArea:grab(kind, pos)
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
function SnapArea:move(pos)
    local drag = self.drag
    if not drag then return end
    local bounds, min = self.bounds, self.min
    if drag.kind == "new" then
        self.x2 = clamp(pos.x - bounds.x, 0, bounds.w)
        self.y2 = clamp(pos.y - bounds.y, 0, bounds.h)
        return
    end
    local dx, dy = pos.x - drag.start.x, pos.y - drag.start.y
    if drag.kind == "inside" then
        local w, h = drag.x2 - drag.x1, drag.y2 - drag.y1
        self.x1 = clamp(drag.x1 + dx, 0, bounds.w - w)
        self.y1 = clamp(drag.y1 + dy, 0, bounds.h - h)
        self.x2, self.y2 = self.x1 + w, self.y1 + h
        return
    end
    -- A corner: its two ends follow, kept the minimum from the others and on the page
    local kind = drag.kind
    if kind == "tl" or kind == "bl" then
        self.x1 = clamp(drag.x1 + dx, 0, self.x2 - min)
    else
        self.x2 = clamp(drag.x2 + dx, self.x1 + min, bounds.w)
    end
    if kind == "tl" or kind == "tr" then
        self.y1 = clamp(drag.y1 + dy, 0, self.y2 - min)
    else
        self.y2 = clamp(drag.y2 + dy, self.y1 + min, bounds.h)
    end
end

--- Lets go: the area in order and at least the minimum, × ✓ placed.
function SnapArea:drop()
    if self.drag and self.drag.kind == "new" then self:grow() end
    self.x1, self.y1, self.x2, self.y2 = self:localRect()
    self.drag = nil
    self.dragging = false
    self:placeBox()
end

-- × ✓ ----------------------------------------------------------------------------------------

-- setActionButtonsPosition: the state's name, then the box's place (bounds' coordinates)
function SnapArea:boxState()
    local bounds = self.bounds
    local x1, y1, x2, y2 = self.x1, self.y1, self.x2, self.y2
    local w, h = x2 - x1, y2 - y1
    local box_w, box_h, arm = self.box_w, self.box_h, self.s
    if w > box_w + 2 * arm and h > box_h + 2 * arm then return "inside" end
    local top, bottom, left, right = y1, bounds.h - y2, x1, bounds.w - x2
    local min_y, min_x = arm + box_h, arm + box_w
    local half_w, half_h = w / 2, h / 2
    if right > box_w / 2 - half_w and left > box_w / 2 - half_w then
        if bottom > min_y then
            return "down"
        elseif top > min_y then
            return "up"
        elseif right > min_x then
            return "right"
        elseif left > min_x then
            return "left"
        end
    elseif bottom > box_h / 2 - half_h and top > box_h / 2 - half_h then
        if right > min_x then
            return "right"
        elseif left > min_x then
            return "left"
        end
    elseif top > box_h / 2 - half_h then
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

function SnapArea:placeBox()
    local bounds = self.bounds
    local x1, y1, x2, y2 = self.x1, self.y1, self.x2, self.y2
    local box_w, box_h, arm = self.box_w, self.box_h, self.s
    local state = self:boxState()
    local box_x, box_y = (x1 + x2 - box_w) / 2, (y1 + y2 - box_h) / 2
    local above, below = y1 - arm - box_h, y2 + arm
    local before, after = x1 - arm - box_w, x2 + arm
    local x, y = box_x, box_y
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
    self.box = Geom:new {
        x = bounds.x + math.floor(x),
        y = bounds.y + math.floor(y),
        w = box_w,
        h = box_h,
    }
    -- The line between the two buttons, the edge between their taps
    self.split = self.box.x + 1 + self.icon_cancel.w
end

-- Drawing ------------------------------------------------------------------------------------

-- An L-shaped corner at (cx, cy), its arms going right or left (dx 1 or -1) and down or up
-- (dy), its outer edges on the point (Corner.qml)
local function corner(bb, corner_x, corner_y, dx, dy, arm, thickness)
    local horizontal_x = dx > 0 and corner_x or corner_x - arm
    local vertical_x = dx > 0 and corner_x or corner_x - thickness
    local horizontal_y = dy > 0 and corner_y or corner_y - thickness
    local vertical_y = dy > 0 and corner_y or corner_y - arm
    Draw.fill(bb, horizontal_x, horizontal_y, arm, thickness, Theme.BLACK)
    Draw.fill(bb, vertical_x, vertical_y, thickness, arm, Theme.BLACK)
end

--- Draws the area on bb (the screen), and × ✓ unless it's being dragged; pressed
--- ("cancel" or "apply") shows that one pressed.
function SnapArea:paint(bb, pressed)
    local rect = self:rect()
    local arm, thickness = self.s, self.t
    local x2, y2 = rect.x + rect.w, rect.y + rect.h
    -- The edges: on the corners' outer edges
    Draw.fill(bb, rect.x, rect.y, rect.w, 1, Theme.BLACK)
    Draw.fill(bb, rect.x, y2 - 1, rect.w, 1, Theme.BLACK)
    Draw.fill(bb, rect.x, rect.y, 1, rect.h, Theme.BLACK)
    Draw.fill(bb, x2 - 1, rect.y, 1, rect.h, Theme.BLACK)
    -- The corners, pointing in; outwards while it's smaller than the minimum
    local i = self:bigEnough() and 1 or -1
    corner(bb, rect.x, rect.y, i, i, arm, thickness)
    corner(bb, x2, rect.y, -i, i, arm, thickness)
    corner(bb, rect.x, y2, i, -i, arm, thickness)
    corner(bb, x2, y2, -i, -i, arm, thickness)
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
function SnapArea:buttonRect(which)
    local box = self.box
    if which == "cancel" then
        return Geom:new { x = box.x, y = box.y, w = self.split - box.x, h = box.h }
    end
    return Geom:new { x = self.split, y = box.y, w = box.x + box.w - self.split, h = box.h }
end

return SnapArea
