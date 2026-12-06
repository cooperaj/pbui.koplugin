--[[--
The firmware's message on entering dictionary mode (DictionaryModeNotification.qml): the
page faded (#80FFFFFF) and, centred, a dialog dp(400) wide with the firmware's border
(defaultDialogBorderThickness, dp(4.32), rounded): "Dictionary mode" in BodyBold with ×,
over a line dp(10) in from either side; the dictionary icon dp(44) below; the message
dp(5) under it, centred; a line across dp(44) below; and "Got it. Do not show this message
again" with its box. A tap anywhere, or ×, closes it; with the box ticked, it isn't shown
again.

The firmware says "translate"; the message says "look it up", as KOReader does.
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local _ = require("gettext")

local CheckDialog = require("pbui/widgets/checkdialog")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local DictNotice = CheckDialog:extend {
    name = "pbui_dict_notice",
}

function DictNotice:layout(screen_w, screen_h)
    local w = math.min(screen_w - dp(30), dp(400))
    local inset = dp(10)
    local border = dp(4.32)
    self.border = border
    local inner = w - 2 * inset
    self.message = TextBoxWidget:new {
        text = _("Dictionary mode is on.\nTap a word to look it up."),
        face = Theme.face("body"),
        width = inner,
        alignment = "center",
    }
    self.check_text = TextBoxWidget:new {
        text = _("Got it. Do not show this message again"),
        face = Theme.face("body"),
        width = inner - dp(3) - Icons.size("checkbox_off").w - dp(4),
    }
    local icon = Icons.size("desktop_app_dictionary")
    local close = Icons.size("close")
    -- Laid out from the dialog's top
    local y = dp(10)
    self.header = { y = y, h = dp(47), inset = inset }
    self.close_rel = Geom:new {
        x = w - inset - close.w,
        y = y + dp(47) - dp(4) - close.h,
        w = close.w,
        h = close.h,
    }
    y = y + dp(47)
    self.line1_y = y
    y = y + 1 + dp(44)
    self.icon_rel = Geom:new { x = math.floor((w - icon.w) / 2), y = y, w = icon.w, h = icon.h }
    y = y + icon.h + dp(5)
    self.message_y = y
    y = y + self.message:getSize().h + dp(44)
    self.line2_y = y
    y = y + 1 + dp(2)
    local check_h = math.max(dp(54), self.check_text:getSize().h)
    self.check_rel = Geom:new { x = inset, y = y, w = inner, h = check_h }
    y = y + check_h + border
    self.dialog = Geom:new {
        x = math.floor((screen_w - w) / 2),
        y = math.floor((screen_h - y) / 2),
        w = w,
        h = y,
    }
end

function DictNotice:paintTo(bb)
    self:paintFade(bb)
    local dialog = self.dialog
    local border = self.border
    Draw.dialogFrame(bb, dialog, border)
    local inset = self.header.inset
    -- The title, at the bottom of its row
    local title_face = Theme.face("body", true)
    local line_h = math.floor(title_face.size * 1.4)
    Draw.text(
        bb,
        _("Dictionary mode"),
        title_face,
        Geom:new {
            x = dialog.x + inset + dp(13),
            y = dialog.y + self.header.y + self.header.h - dp(10) - line_h,
            w = self.close_rel.x - inset - dp(13),
            h = line_h,
        },
        "left"
    )
    self:paintClose(bb)
    Draw.fill(bb, dialog.x + inset, dialog.y + self.line1_y, dialog.w - 2 * inset, 1, Theme.BLACK)
    Draw.icon(bb, "desktop_app_dictionary", self:abs(self.icon_rel))
    self.message:paintTo(bb, dialog.x + inset, dialog.y + self.message_y)
    Draw.fill(bb, dialog.x + border, dialog.y + self.line2_y, dialog.w - 2 * border, 1, Theme.BLACK)
    local check_rect = self.check_rel
    local box = Icons.size("checkbox_off")
    Draw.icon(
        bb,
        self.checked and "checkbox_on" or "checkbox_off",
        Geom:new {
            x = dialog.x + check_rect.x + dp(3),
            y = dialog.y + check_rect.y,
            w = box.w,
            h = check_rect.h,
        }
    )
    local check_text = self.check_text
    check_text:paintTo(
        bb,
        dialog.x + check_rect.x + dp(3) + box.w + dp(4),
        dialog.y + check_rect.y + math.floor((check_rect.h - check_text:getSize().h) / 2)
    )
end

function DictNotice:freeContent()
    self.message:free()
    self.check_text:free()
end

-- The box (and its text) ticks and unticks; × (shows no press) closes it
function DictNotice:layoutTargets()
    self.targets = {
        self:checkTarget(),
        {
            rect = self:abs(self.close_rel),
            plain = true,
            action = function()
                self:onClose()
            end,
        },
    }
end

-- Elsewhere in the dialog does nothing; outside it closes it
function DictNotice:onTapElse(pos)
    if pos:intersectWith(self.dialog) then return true end
    return self:onClose()
end

return DictNotice
