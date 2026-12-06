--[[--
Note mode's help (NotesModeHelp.qml), "Creating notes": shown on entering the mode until
"Do not show" is ticked, and from the toolbar's ?. The page under the toolbar faded
(#80FFFFFF); centred, a dialog dp(454) wide with the firmware's border: dp(18) down, the
title in BodyBold dp(9) in with × (dp(34) wide) at the right; a line; then a row for each
tool, at least dp(54) high, its icon dp(9) in and its text in BodyS dp(5) after it, lines
between; then a line across the dialog and, centred, "Do not show" with its box (only while
the help still shows on entering). Its text and lines sit dp(19) in from the border.

Only × closes it; the box ticks and unticks, and takes effect at once.

The rows are the stock ones for the tools the plugin has: the marker, comment, the camera
(screenshots, snapshot.lua), the eraser (its text without pencil lines) and the notes
list. The firmware's pencil row is left out with that tool.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local _ = require("gettext")

local CheckDialog = require("pbui/widgets/checkdialog")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local NoteHelp = CheckDialog:extend {
    name = "pbui_note_help",
    -- Shows "Do not show", unticked
    show_checkbox = true,
}

local function rows()
    local marker = Device:hasColorScreen() and _("Mark text with the color marker.")
        or _("Mark text with the marker.")
    return {
        { icon = "marker", text = marker },
        { icon = "comment", text = _("Add comment") },
        {
            icon = "camera",
            text = _(
                "Save the part of the page as an image simply drawing a line from the first to the last point." -- luacheck: ignore 631
            ),
        },
        {
            icon = "eraser",
            text = _("Eraser removes a marker completely; the text of the book will remain."),
        },
        { icon = "list_menu", text = _("All notes are saved in synopsis of the book.") },
    }
end

function NoteHelp:layout(screen_w, screen_h)
    local border = dp(4.32)
    self.border = border
    local w = math.min(screen_w - dp(16), dp(454))
    local inset = dp(19)
    self.inset = inset
    local inner = w - 2 * inset
    local y = border + dp(18)
    -- The header: the title at its foot, × beside it
    local title_face = Theme.face("body", true)
    self.title_face = title_face
    local line_h = math.floor(title_face.size * 1.4)
    local close = Icons.size("close")
    -- As high as the title; × stands up out of it, as the firmware's does
    local header_h = line_h
    self.close_rel = Geom:new {
        x = w - inset - dp(34),
        y = y + header_h - dp(2) - close.h,
        w = dp(34),
        h = close.h,
    }
    self.title_rel = Geom:new {
        x = inset + dp(9),
        y = y + header_h - dp(6) - line_h,
        w = self.close_rel.x - inset - dp(9),
        h = line_h,
    }
    y = y + header_h
    self.lines = { { x = inset, y = y, w = inner } }
    y = y + 1
    self.rows = {}
    local face = Theme.face("body_small")
    for i, row in ipairs(rows()) do
        local icon = Icons.size(row.icon)
        local text_x = inset + dp(9) + icon.w + dp(5)
        local text_box =
            TextBoxWidget:new { text = row.text, face = face, width = w - inset - dp(5) - text_x }
        local h = math.max(text_box:getSize().h, dp(54))
        table.insert(self.rows, {
            icon = row.icon,
            icon_rect = Geom:new { x = inset + dp(9), y = y, w = icon.w, h = h },
            text = text_box,
            text_x = text_x,
            text_y = y + math.floor((h - text_box:getSize().h) / 2),
        })
        y = y + h
        if i < #rows() then
            table.insert(self.lines, { x = inset, y = y, w = inner })
            y = y + 1
        end
    end
    if self.show_checkbox then
        table.insert(self.lines, { x = border, y = y, w = w - 2 * border })
        y = y + 1
        self.check_rel = Geom:new { x = border, y = y, w = w - 2 * border, h = dp(60) }
        y = y + dp(60)
    end
    y = y + border
    self.dialog = Geom:new {
        x = math.floor((screen_w - w) / 2),
        y = math.floor((screen_h - y) / 2),
        w = w,
        h = y,
    }
end

function NoteHelp:paintTo(bb)
    self:paintFade(bb)
    local dialog, border = self.dialog, self.border
    Draw.dialogFrame(bb, dialog, border)
    Draw.text(bb, _("Creating notes"), self.title_face, self:abs(self.title_rel), "left")
    self:paintClose(bb)
    for _index, l in ipairs(self.lines) do
        Draw.fill(bb, dialog.x + l.x, dialog.y + l.y, l.w, 1, Theme.BLACK)
    end
    for _index, row in ipairs(self.rows) do
        Draw.icon(bb, row.icon, self:abs(row.icon_rect))
        row.text:paintTo(bb, dialog.x + row.text_x, dialog.y + row.text_y)
    end
    if self.check_rel then
        local check_rect = self.check_rel
        local box = Icons.size("checkbox_off")
        local face = Theme.face("body")
        local text = _("Do not show")
        local text_w = Draw.textWidth(text, face)
        local gap = dp(12)
        local x = dialog.x + check_rect.x + math.floor((check_rect.w - box.w - gap - text_w) / 2)
        Draw.icon(
            bb,
            self.checked and "checkbox_on" or "checkbox_off",
            Geom:new { x = x, y = dialog.y + check_rect.y, w = box.w, h = check_rect.h }
        )
        Draw.text(
            bb,
            text,
            face,
            Geom:new {
                x = x + box.w + gap,
                y = dialog.y + check_rect.y,
                w = text_w,
                h = check_rect.h,
            },
            "left"
        )
    end
end

function NoteHelp:freeContent()
    for _index, row in ipairs(self.rows) do
        row.text:free()
    end
end

-- The box, then × (shows no press), with room around it as the firmware's button has
function NoteHelp:layoutTargets()
    local close_rect = self:abs(self.close_rel)
    self.targets = {}
    if self.check_rel then table.insert(self.targets, self:checkTarget()) end
    table.insert(self.targets, {
        rect = close_rect,
        hit = Geom:new {
            x = close_rect.x - dp(10),
            y = close_rect.y - dp(10),
            w = close_rect.w + dp(20),
            h = close_rect.h + dp(20),
        },
        plain = true,
        action = function()
            self:onClose()
        end,
    })
end

return NoteHelp
