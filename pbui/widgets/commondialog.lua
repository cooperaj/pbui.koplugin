--[[--
The firmware's common dialog (common-resources/qml/CommonDialog.qml; the
`snapshot-delete-dialog` capture): over what's beneath faded, a dialog dp(59) in from either
side (dp(44) in landscape), centred down the screen, with the firmware's border
(defaultDialogBorderThickness, dp(4.32), rounded).

Down it: dp(18); the title in BodyBold dp(22) in, × dp(13) in from the right, the row as
high as ×; 2 px; a line dp(19) in from either side; dp(19); the message dp(30) in from
either side, at least dp(54) high; dp(19); the buttons across the inside of the border,
as buttonrow.lua lays them out: equal shares, at least defaultButtonsHeight (dp(56))
high or as their text needs (it wraps: "DELETE SCREENSHOT" takes two lines), in capitals,
centred, a 1 px line above them and between them.

× or Back closes it with nothing chosen; a tap elsewhere does nothing.
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")

local ButtonRow = require("pbui/widgets/buttonrow")
local CheckDialog = require("pbui/widgets/checkdialog")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local CommonDialog = CheckDialog:extend {
    name = "pbui_common_dialog",
    title = nil,
    text = nil,
    -- The buttons' texts, left to right
    buttons = nil,
    -- Called with the button's number, once the dialog has closed
    on_choose = nil,
}

function CommonDialog:layout(sw, sh)
    local landscape = sw > sh
    local margin = landscape and dp(44) or dp(59)
    local border = dp(4.32)
    self.border = border
    local w = sw - 2 * margin
    local close = Icons.size("close")
    local y = dp(18)
    self.close_rel = Geom:new { x = w - dp(13) - close.w, y = y, w = close.w, h = close.h }
    self.title_rel = Geom:new { x = dp(22), y = y, w = self.close_rel.x - dp(22), h = close.h }
    y = y + close.h + 2
    self.line_y = y
    y = y + 1 + dp(19)
    self.message = TextBoxWidget:new {
        text = self.text or "",
        face = Theme.face("body"),
        width = w - 2 * dp(30),
    }
    local text_h = math.max(dp(54), self.message:getSize().h)
    self.message_rel = Geom:new { x = dp(30), y = y, w = w - 2 * dp(30), h = text_h }
    y = y + text_h + dp(19)
    -- The buttons (buttonrow.lua): equal shares, as high as the tallest text needs
    if self.row then self.row:free() end
    self.row = ButtonRow.new { w = w, border = border, y = y, labels = self.buttons, qml = true }
    self.cells = self.row.cells
    y = y + self.row.h + border
    self.dialog = Geom:new { x = margin, y = math.floor((sh - y) / 2), w = w, h = y }
end

function CommonDialog:paintTo(bb)
    self:paintFade(bb)
    local d = self.dialog
    local border = self.border
    Draw.dialogFrame(bb, d, border)
    Draw.text(bb, self.title or "", Theme.face("body", true), self:abs(self.title_rel), "left")
    self:paintClose(bb)
    Draw.fill(bb, d.x + dp(19), d.y + self.line_y, d.w - 2 * dp(19), 1, Theme.BLACK)
    local m = self:abs(self.message_rel)
    local mh = self.message:getSize().h
    self.message:paintTo(bb, m.x, m.y + math.floor((m.h - mh) / 2))
    self.row:paint(bb, d, self.pressed)
end

function CommonDialog:freeContent()
    self.message:free()
    if self.row then self.row:free() end
    self.row = nil
end

function CommonDialog:onTap(_, ges)
    local pos = ges.pos
    if pos:intersectWith(self:abs(self.close_rel)) then
        return self:press("close", self:abs(self.close_rel), function()
            self:onClose()
        end)
    end
    local i, r = self.row:at(self.dialog, pos)
    if i then
        return self:press(i, r, function()
            self:onClose()
            if self.on_choose then self.on_choose(i) end
        end)
    end
    return true
end

return CommonDialog
