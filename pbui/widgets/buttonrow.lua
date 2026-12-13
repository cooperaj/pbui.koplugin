--[[--
The firmware's row of buttons along a dialog's bottom, split as a native question's or as
CommonDialog.qml's.
Reproduces DialogFooter, CommonDialog.qml; captures `eraser-dialog-*`, `snapshot-delete-dialog`.
Detail: SilverBullet Projects/pbui/Stock reader (Button rows and the common dialog)
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local Utf8Proc = require("ffi/utf8proc")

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
    local function divider(i)
        if args.qml then
            return border - 2 - i + i * math.floor((w - 2 * border) / label_count + 0.5)
        end
        return math.floor(w * i / label_count)
    end
    -- The line above, in the row's height (qml) or over it
    local line = args.qml and 1 or 0
    for i, label in ipairs(args.labels) do
        local x0 = i == 1 and border or divider(i - 1) + 1
        local x1 = i == label_count and w - border or divider(i)
        local text = TextBoxWidget:new(Draw.ownDirection {
            text = Utf8Proc.uppercase_dumb(label),
            face = face,
            width = x1 - x0 - 2 * dp(10),
            alignment = "center",
        })
        h = math.max(h, text:getSize().h + dp(8) + line)
        self.cells[i] = { label = label, x = x0, w = x1 - x0, text = text }
    end
    for _index, c in ipairs(self.cells) do
        c.rel = Geom:new { x = c.x, y = y + 1, w = c.w, h = h - line }
    end
    self.h = h + 1 - line
    return self
end

-- A pressed button inverted, kept inside the dialog's frame ({ border, radius }, as
-- Draw.dialogFrame takes them), which the buttons may reach into (Dialog.qml's sit half the
-- border in). Where it meets one of the frame's rounded inner corners the corner's square is
-- black, as both the frame and the pressed button are.
local function invertInFrame(bb, dimen, frame, x, y, w, h)
    if not frame then return Draw.invertRegion(bb, x, y, w, h) end
    local border = frame.border
    local left, right = dimen.x + border, dimen.x + dimen.w - border
    local top, bottom = dimen.y + border, dimen.y + dimen.h - border
    local x0, y0 = math.max(x, left), math.max(y, top)
    local x1, y1 = math.min(x + w, right), math.min(y + h, bottom)
    if x1 <= x0 or y1 <= y0 then return end
    Draw.invertRegion(bb, x0, y0, x1 - x0, y1 - y0)
    local r = math.max(0, Draw.dialogRadius(border, frame.radius) - border)
    if r == 0 or y1 ~= bottom then return end
    if x0 == left then Draw.fill(bb, left, bottom - r, r, r, Theme.BLACK) end
    if x1 == right then Draw.fill(bb, right - r, bottom - r, r, r, Theme.BLACK) end
end

--- Drawn in the dialog at d (its box on the screen); pressed: the button's number, if any;
--- frame: the dialog's frame, { border, radius } as Draw.dialogFrame takes them, for the
--- pressed button to stay inside
function ButtonRow:paint(bb, dimen, pressed, frame)
    Draw.fill(bb, dimen.x + self.border, dimen.y + self.y, self.w - 2 * self.border, 1, Theme.BLACK)
    for i, cell in ipairs(self.cells) do
        local rel = cell.rel
        local x, y = dimen.x + rel.x, dimen.y + rel.y
        if i > 1 then Draw.fill(bb, x - 1, y, 1, rel.h, Theme.BLACK) end
        local th = cell.text:getSize().h
        cell.text:paintTo(bb, x + dp(10), y + math.floor((rel.h - th) / 2))
        if pressed == i then invertInFrame(bb, dimen, frame, x, y, rel.w, rel.h) end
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
