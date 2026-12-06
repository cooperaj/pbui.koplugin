--[[--
A screenshot note's preview (reader-qml/notes/SnapshotPreview.qml; the `snapshot-preview`
capture), from a tap on its margin icon (noteicons.lua, notekinds.lua): over the page faded
(#80FFFFFF), a dialog dp(59) in from either side (dp(44) in landscape), centred down the
screen, with the firmware's border (defaultDialogBorderThickness, dp(4.32), rounded).

Down it, its content dp(19) in from either side of the frame's outer edge: dp(18); "Screenshot"
(@KA_scrn) in BodyBold dp(9) in and dp(6) up from the bottom of its dp(30) row, × at the row's right
(dp(2) up); a line; dp(19); the crop, dp(11) in (centred across in landscape when there's no
comment), scaled down to fit (never up) and framed by a 1 px line; dp(19); a line across the whole
dialog; the buttons' row (defaultButtonsHeight, dp(56)): Edit screenshot
(reader_preview_edit_snapshot and its text) at the left, add comment and the trash at the right; the
Edit button's padding (dp(8) before its icon, dp(10) to its text) is the capture's.

× or Back closes it; a tap elsewhere does nothing (the firmware's MouseArea takes them).
With a comment (the `snapshot-preview-comment` capture): dp(19) under the crop, dp(11) in
from either side, the comment in a 1 px box with note_comment_pointer dp(16) in along its
top, pointing up at the crop; the text dp(11) in, the box between dp(54) and dp(240)
(dp(140) in landscape) high for it, plus dp(11) above and below (longer text is cut short
with an ellipsis); and no add comment button. A tap on it edits it; add comment adds one
(the comment dialog, notedialogs.lua's editComment): the preview then opens again on
the note as it is.

The trash (SnapshotPreview.qml's delete_btn): without a comment, the note goes at once,
with its files; with one, the firmware's common dialog (commondialog.lua; the
`snapshot-delete-dialog` capture): "Do you want to delete the whole note, comment or
screenshot?", DELETE ALL | DELETE SCREENSHOT | DELETE COMMENT. The first two close the
preview; DELETE COMMENT leaves it open on the note without its comment (snapnote.lua).

Edit screenshot: unlike the firmware, which offers a new dp(160) square in the middle,
note mode opens with the note's own area up again (user, 2026-12-02: a true edit), ✓
taking it again for the note (notemodesnap.lua's editSnapshot, opened through
ui.pbui.state.edit_snapshot, which main.lua sets: note mode requires this module).
]]

local Geom = require("ui/geometry")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local logger = require("logger")

local TextBoxWidget = require("ui/widget/textboxwidget")

local Annotations = require("pbui/notes/annotations")
local CheckDialog = require("pbui/widgets/checkdialog")
local CommonDialog = require("pbui/widgets/commondialog")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local NoteDialogs = require("pbui/notes/notedialogs")
local SnapNote = require("pbui/snap/snapnote")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local SnapPreview = CheckDialog:extend {
    name = "pbui_snap_preview",
    -- The screenshot note
    item = nil,
}

local BUTTONS_H = 56 -- defaultButtonsHeight, in dp

function SnapPreview:init()
    -- The crop may be in colour
    self.dithered = true
    CheckDialog.init(self)
end

-- The crop, scaled down to fit w x h (never up); nil if it can't be had
local function loadCrop(item, max_w, max_h)
    local path = SnapNote.cropPath(item)
    local image = path and RenderImage:renderImageFile(path)
    if not image then
        logger.warn(
            "pbui: no screenshot to preview",
            item.pbui_snapshot and item.pbui_snapshot.file
        )
        return
    end
    local w, h = image:getWidth(), image:getHeight()
    local scale = math.min(1, max_w / w, max_h / h)
    if scale < 1 then
        return RenderImage:scaleBlitBuffer(
            image,
            math.max(1, math.ceil(w * scale)),
            math.max(1, math.ceil(h * scale)),
            true
        )
    end
    return image
end

function SnapPreview:layout(sw, sh)
    local landscape = sw > sh
    local margin = landscape and dp(44) or dp(59)
    local border = dp(4.32)
    self.border = border
    local w = sw - 2 * margin
    -- The content's margins are from the frame's outer edge (the border is drawn inside it)
    local col_x = dp(19)
    local col_w = w - 2 * col_x
    local close = Icons.size("close")
    local buttons_h = dp(BUTTONS_H)
    -- The comment, if there's one, and its box
    local note = self.item.note
    self.has_comment = Annotations.hasComment(self.item)
    local comment_h = 0
    if self.has_comment then
        local text_w = col_w - 2 * dp(11) - 2 - 2 * dp(11)
        local max_text_h = landscape and dp(140) or dp(240)
        self.comment_text = TextBoxWidget:new {
            text = note,
            face = Theme.face("body"),
            width = text_w,
            height = max_text_h,
            height_adjust = true,
            height_overflow_show_ellipsis = true,
        }
        local text_h = math.max(dp(54), math.min(max_text_h, self.comment_text:getSize().h))
        comment_h = text_h + 2 * dp(11) + 2
    end
    -- Everything down the dialog but the crop
    local fixed = dp(18)
        + dp(30)
        + 1
        + dp(19)
        + dp(19)
        + 1
        + buttons_h
        + (self.has_comment and dp(19) + comment_h or 0)
    local max_h = sh - 2 * margin - fixed - border
    local max_w = col_w - 2 * dp(11) - 1
    self.image = loadCrop(self.item, max_w, max_h)
    local iw = self.image and self.image:getWidth() or max_w
    local ih = self.image and self.image:getHeight() or dp(54)
    -- Laid out from the dialog's top
    local y = border + dp(18)
    self.title_rel =
        Geom:new { x = col_x + dp(9), y = y, w = col_w - dp(9) - dp(34), h = dp(30) - dp(6) }
    self.close_rel = Geom:new {
        x = col_x + col_w - dp(34),
        y = y + dp(30) - dp(2) - close.h,
        w = dp(34),
        h = close.h,
    }
    y = y + dp(30)
    self.line1 = { x = col_x, y = y, w = col_w }
    y = y + 1 + dp(19)
    local ix = (landscape and not self.has_comment) and math.floor((w - iw - 1) / 2)
        or col_x + dp(11)
    self.image_rel = Geom:new { x = ix, y = y, w = iw, h = ih }
    y = y + ih + 1
    if self.has_comment then
        y = y + dp(19)
        self.comment_rel =
            Geom:new { x = col_x + dp(11), y = y, w = col_w - 2 * dp(11), h = comment_h }
        y = y + comment_h
    end
    y = y + dp(19)
    self.line2_y = y
    y = y + 1
    -- The buttons: Edit screenshot's icon and text at the left, comment and trash at the right
    local edit_icon = Icons.size("reader_preview_edit_snapshot")
    local face = Theme.face("body")
    local text = _("Edit screenshot")
    local text_w = Draw.textWidth(text, face)
    self.edit_text = text
    -- The button's own padding before its icon, dp(8), and dp(10) to its text (the capture)
    self.edit_rel = Geom:new {
        x = col_x,
        y = y,
        w = dp(8) + edit_icon.w + dp(10) + text_w + dp(11),
        h = buttons_h,
    }
    self.edit_icon_rel = Geom:new { x = col_x + dp(8), y = y, w = edit_icon.w, h = buttons_h }
    self.edit_text_rel = Geom:new {
        x = col_x + dp(8) + edit_icon.w + dp(10),
        y = y,
        w = text_w + dp(11),
        h = buttons_h,
    }
    local trash = Icons.size("trash")
    local comment = Icons.size("comment")
    self.trash_rel = Geom:new { x = col_x + col_w - trash.w, y = y, w = trash.w, h = buttons_h }
    -- Add comment: without a comment, and where the note has a word to highlight
    self.add_rel = nil
    if not self.has_comment and SnapNote.canComment(self.item) then
        self.add_rel =
            Geom:new { x = self.trash_rel.x - comment.w, y = y, w = comment.w, h = buttons_h }
    end
    y = y + buttons_h + border
    self.dialog = Geom:new { x = margin, y = math.floor((sh - y) / 2), w = w, h = y }
end

function SnapPreview:paintTo(bb)
    self:paintFade(bb)
    local d = self.dialog
    local border = self.border
    Draw.dialogFrame(bb, d, border)
    Draw.text(bb, _("Screenshot"), Theme.face("body", true), self:abs(self.title_rel), "left")
    self:paintClose(bb)
    local l1 = self.line1
    Draw.fill(bb, d.x + l1.x, d.y + l1.y, l1.w, 1, Theme.BLACK)
    -- The crop, framed: the frame a pixel beyond its right and bottom, as the firmware's
    local r = self:abs(self.image_rel)
    if self.image then Draw.blitFrom(bb, self.image, r.x, r.y, 0, 0, r.w, r.h) end
    bb:paintBorder(r.x, r.y, r.w + 1, r.h + 1, 1, Theme.BLACK)
    -- The comment in its box, the pointer over the box's top line
    if self.comment_rel then
        local c = self:abs(self.comment_rel)
        bb:paintBorder(c.x, c.y, c.w, c.h, 1, Theme.BLACK)
        local pointer = Icons.size("note_comment_pointer")
        local pr =
            Geom:new { x = c.x + dp(16), y = c.y - pointer.h + 1, w = pointer.w, h = pointer.h }
        Draw.fill(bb, pr.x, c.y, pr.w, 1, Theme.WHITE)
        Draw.iconInk(bb, "note_comment_pointer", pr)
        local t = self.comment_text
        t:paintTo(bb, c.x + 1 + dp(11), c.y + 1 + dp(11))
    end
    Draw.fill(bb, d.x + border, d.y + self.line2_y, d.w - 2 * border, 1, Theme.BLACK)
    -- The buttons
    Draw.icon(bb, "reader_preview_edit_snapshot", self:abs(self.edit_icon_rel))
    Draw.text(bb, self.edit_text, Theme.face("body"), self:abs(self.edit_text_rel), "left")
    if self.pressed == "edit" then
        local e = self:abs(self.edit_rel)
        Draw.invertRegion(bb, e.x, e.y, e.w, e.h)
    end
    if self.add_rel then
        Draw.icon(
            bb,
            self.pressed == "comment" and "comment_inv" or "comment",
            self:abs(self.add_rel)
        )
    end
    Draw.icon(bb, self.pressed == "trash" and "ps_trash_inv" or "trash", self:abs(self.trash_rel))
end

function SnapPreview:freeContent()
    if self.image then
        self.image:free()
        self.image = nil
    end
    if self.comment_text then
        self.comment_text:free()
        self.comment_text = nil
    end
end

-- The comment dialog, adding or editing; the preview opens again on the note as it's left
function SnapPreview:editComment()
    local ui = self.ui
    self:letGo()
    NoteDialogs.editComment(ui.highlight, self.item, SnapNote.COMMENT, {
        on_done = function(item)
            self:onClose()
            SnapPreview.open(ui, item)
        end,
    })
end

-- The preview redrawn with its buttons let go, before a dialog opens over it: the dialog
-- fades the screen as it is at its first paint, which would keep the press in it
function SnapPreview:letGo()
    UIManager:setDirty(self, "ui", self.dialog)
    UIManager:forceRePaint()
end

-- The trash: at once without a comment, else the firmware's three-button dialog
function SnapPreview:delete()
    local ui, item = self.ui, self.item
    if not self.has_comment then
        SnapNote.deleteAll(ui, item)
        return self:onClose()
    end
    self:letGo()
    CommonDialog:new({
        title = _("Screenshot"),
        text = _("Do you want to delete the whole note, comment or screenshot?"),
        buttons = { _("Delete all"), _("Delete screenshot"), _("Delete comment") },
        on_choose = function(i)
            if i == 1 then
                SnapNote.deleteAll(ui, item)
                self:onClose()
            elseif i == 2 then
                SnapNote.deleteScreenshot(ui, item)
                self:onClose()
            else
                local new = SnapNote.removeComment(ui, item)
                self:onClose()
                SnapPreview.open(ui, new)
            end
        end,
    }):show()
end

-- Edit screenshot: note mode, with the note's area up again
function SnapPreview:editShot()
    local ui, item = self.ui, self.item
    self:onClose()
    -- Note mode, opened by main.lua (ui.pbui.state.edit_snapshot): it requires this, through the
    -- margin icons and the note kinds
    if ui.pbui.state.edit_snapshot then ui.pbui.state.edit_snapshot(item) end
end

function SnapPreview:onTap(_, ges)
    local pos = ges.pos
    local controls = {
        {
            "close",
            self.close_rel,
            function()
                self:onClose()
            end,
        },
        {
            "edit",
            self.edit_rel,
            function()
                self:editShot()
            end,
        },
        {
            "comment",
            self.add_rel,
            function()
                self:editComment()
            end,
        },
        {
            "trash",
            self.trash_rel,
            function()
                self:delete()
            end,
        },
    }
    for _, c in ipairs(controls) do
        local rect = c[2] and self:abs(c[2])
        if rect and pos:intersectWith(rect) then return self:press(c[1], rect, c[3]) end
    end
    -- The comment: a tap edits it
    if self.comment_rel and pos:intersectWith(self:abs(self.comment_rel)) then
        self:editComment()
    end
    return true
end

--- Opens the preview of a screenshot note.
function SnapPreview.open(ui, item)
    local preview = SnapPreview:new { ui = ui, item = item }
    preview:show()
    return preview
end

return SnapPreview
