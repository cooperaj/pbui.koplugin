--[[--
The firmware's row of buttons along a dialog's bottom: a 1 px line across the inside of
the border, then the buttons, a 1 px line between each two, each label in capitals,
centred, wrapping when it's too long for its button ("DELETE SCREENSHOT"); the row as high
as min_h or as the tallest label needs. A pressed button is inverted. Two ways of
splitting it, as the firmware has:

- the native question's (and the shared controls' DialogFooter, pbmessage.lua): the line
  above the buttons, the box split as its width divides (two meet at its middle; the
  `eraser-dialog-*` captures);
- `qml = true`, CommonDialog.qml's TextButtons (commondialog.lua; the
  `snapshot-delete-dialog` capture to the pixel): each round(inside / n) wide with a 1 px
  border, the next overlapping it by a pixel, the first 2 px under the frame's border;
  their top borders make the line, inside min_h.

Positions are relative to the dialog's box, as its dialog's other parts are.
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")

local Draw = require("pbui/base/draw")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local ButtonRow = {}
ButtonRow.__index = ButtonRow

--- A row for a box `w` wide with a border `border` thick: the line at `y`, the buttons
--- under it. args: labels, face (Body by default), min_h (dp(56) by default), qml (the
--- split above). row.h is its height, line included; row.cells[i] = { label, rel }.
function ButtonRow.new(args)
    local self = setmetatable({}, ButtonRow)
    local w, border, y = args.w, args.border, args.y
    local face = args.face or Theme.face("body")
    local label_count = #args.labels
    self.border, self.y, self.w = border, y, w
    self.cells = {}
    local h = args.min_h or dp(56)
    -- Where the line after the i-th button is
    local function divider(i)
        if args.qml then
            return border - 2 - i + i * math.floor((w - 2 * border) / label_count + 0.5)
        end
        return math.floor(w * i / label_count)
    end
    -- The line above, in the row's height (qml) or over it
    local line = args.qml and 1 or 0
    for i, label in ipairs(args.labels) do
        -- Its share of the box, inside the border, between the lines
        local x0 = i == 1 and border or divider(i - 1) + 1
        local x1 = i == label_count and w - border or divider(i)
        local text = TextBoxWidget:new {
            text = label:upper(),
            face = face,
            width = x1 - x0 - 2 * dp(10),
            alignment = "center",
        }
        h = math.max(h, text:getSize().h + dp(8) + line)
        self.cells[i] = { label = label, x = x0, w = x1 - x0, text = text }
    end
    for _index, c in ipairs(self.cells) do
        c.rel = Geom:new { x = c.x, y = y + 1, w = c.w, h = h - line }
    end
    self.h = h + 1 - line
    return self
end

--- Drawn in the dialog at d (its box on the screen); pressed: the button's number, if any
function ButtonRow:paint(bb, dimen, pressed)
    Draw.fill(bb, dimen.x + self.border, dimen.y + self.y, self.w - 2 * self.border, 1, Theme.BLACK)
    for i, cell in ipairs(self.cells) do
        local rel = cell.rel
        local x, y = dimen.x + rel.x, dimen.y + rel.y
        if i > 1 then Draw.fill(bb, x - 1, y, 1, rel.h, Theme.BLACK) end
        local th = cell.text:getSize().h
        cell.text:paintTo(bb, x + dp(10), y + math.floor((rel.h - th) / 2))
        if pressed == i then Draw.invertRegion(bb, x, y, rel.w, rel.h) end
    end
end

--- The i-th button's rect on the screen, in the dialog at d (its box on the screen)
function ButtonRow:rect(d, i)
    local r = self.cells[i].rel
    return Geom:new { x = d.x + r.x, y = d.y + r.y, w = r.w, h = r.h }
end

function ButtonRow:free()
    for _index, c in ipairs(self.cells) do
        c.text:free()
    end
end

return ButtonRow
