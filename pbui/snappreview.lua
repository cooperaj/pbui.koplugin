--[[--
A screenshot note's preview (reader-qml/notes/SnapshotPreview.qml; the `snapshot-preview`
capture), from a tap on its margin icon (noteicons.lua, notekinds.lua): over the page faded
(#80FFFFFF), a dialog dp(59) in from either side (dp(44) in landscape), centred down the
screen, with the firmware's border (defaultDialogBorderThickness, dp(4.32), rounded).

Down it, its content dp(19) in from either side of the frame's outer edge: dp(18); "Screenshot" (@KA_scrn) in
BodyBold dp(9) in and dp(6) up from the bottom of its dp(30) row, × at the row's right
(dp(2) up); a line; dp(19); the crop, dp(11) in (centred across in landscape when there's
no comment), scaled down to fit (never up) and framed by a 1 px line; dp(19); a line across
the whole dialog; the buttons' row (defaultButtonsHeight, dp(56)): Edit screenshot
(reader_preview_edit_snapshot and its text) at the left, add comment and the trash at the
right; the Edit button's padding (dp(8) before its icon, dp(10) to its text) is the
capture's.

× or Back closes it; a tap elsewhere does nothing (the firmware's MouseArea takes them).
The buttons are the later steps of the screenshot notes: comment (5), delete (6), Edit
screenshot (7); for now they only show pressed.
]]

local Geom = require("ui/geometry")
local RenderImage = require("ui/renderimage")
local logger = require("logger")
local _ = require("gettext")

local CheckDialog = require("pbui/checkdialog")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local SnapNote = require("pbui/snapnote")
local Theme = require("pbui/theme")

local dp = Theme.dp

local SnapPreview = CheckDialog:extend{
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
        logger.warn("pbui: no screenshot to preview", item.pbui_snapshot and item.pbui_snapshot.file)
        return
    end
    local w, h = image:getWidth(), image:getHeight()
    local scale = math.min(1, max_w / w, max_h / h)
    if scale < 1 then
        return RenderImage:scaleBlitBuffer(image, math.max(1, math.ceil(w * scale)), math.max(1, math.ceil(h * scale)), true)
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
    -- Everything down the dialog but the crop
    local fixed = dp(18) + dp(30) + 1 + dp(19) + dp(19) + 1 + buttons_h
    local max_h = sh - 2 * margin - fixed - border
    local max_w = col_w - 2 * dp(11) - 1
    self.image = loadCrop(self.item, max_w, max_h)
    local iw = self.image and self.image:getWidth() or max_w
    local ih = self.image and self.image:getHeight() or dp(54)
    -- Laid out from the dialog's top
    local y = border + dp(18)
    self.title_rel = Geom:new{ x = col_x + dp(9), y = y, w = col_w - dp(9) - dp(34), h = dp(30) - dp(6) }
    self.close_rel = Geom:new{ x = col_x + col_w - dp(34), y = y + dp(30) - dp(2) - close.h, w = dp(34), h = close.h }
    y = y + dp(30)
    self.line1 = { x = col_x, y = y, w = col_w }
    y = y + 1 + dp(19)
    local ix = landscape and math.floor((w - iw - 1) / 2) or col_x + dp(11)
    self.image_rel = Geom:new{ x = ix, y = y, w = iw, h = ih }
    y = y + ih + 1 + dp(19)
    self.line2_y = y
    y = y + 1
    -- The buttons: Edit screenshot's icon and text at the left, comment and trash at the right
    local edit_icon = Icons.size("reader_preview_edit_snapshot")
    local face = Theme.face("body")
    local text = _("Edit screenshot")
    local text_w = Draw.textWidth(text, face)
    self.edit_text = text
    -- The button's own padding before its icon, dp(8), and dp(10) to its text (the capture)
    self.edit_rel = Geom:new{ x = col_x, y = y, w = dp(8) + edit_icon.w + dp(10) + text_w + dp(11), h = buttons_h }
    self.edit_icon_rel = Geom:new{ x = col_x + dp(8), y = y, w = edit_icon.w, h = buttons_h }
    self.edit_text_rel = Geom:new{ x = col_x + dp(8) + edit_icon.w + dp(10), y = y, w = text_w + dp(11), h = buttons_h }
    local trash = Icons.size("trash")
    local comment = Icons.size("comment")
    self.trash_rel = Geom:new{ x = col_x + col_w - trash.w, y = y, w = trash.w, h = buttons_h }
    self.comment_rel = Geom:new{ x = self.trash_rel.x - comment.w, y = y, w = comment.w, h = buttons_h }
    y = y + buttons_h + border
    self.dialog = Geom:new{ x = margin, y = math.floor((sh - y) / 2), w = w, h = y }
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
    if self.image then
        Draw.blitFrom(bb, self.image, r.x, r.y, 0, 0, r.w, r.h)
    end
    bb:paintBorder(r.x, r.y, r.w + 1, r.h + 1, 1, Theme.BLACK)
    Draw.fill(bb, d.x + border, d.y + self.line2_y, d.w - 2 * border, 1, Theme.BLACK)
    -- The buttons
    Draw.icon(bb, "reader_preview_edit_snapshot", self:abs(self.edit_icon_rel))
    Draw.text(bb, self.edit_text, Theme.face("body"), self:abs(self.edit_text_rel), "left")
    if self.pressed == "edit" then
        local e = self:abs(self.edit_rel)
        Draw.invertRegion(bb, e.x, e.y, e.w, e.h)
    end
    Draw.icon(bb, self.pressed == "comment" and "comment_inv" or "comment", self:abs(self.comment_rel))
    Draw.icon(bb, self.pressed == "trash" and "ps_trash_inv" or "trash", self:abs(self.trash_rel))
end

function SnapPreview:freeContent()
    if self.image then
        self.image:free()
        self.image = nil
    end
end

-- The firmware's later steps: shown pressed, nothing yet
local function notYet(what)
    return function() logger.info("pbui: screenshot preview,", what, "comes in a later step") end
end

function SnapPreview:onTap(_, ges)
    local pos = ges.pos
    local controls = {
        { "close", self.close_rel, function() self:onClose() end },
        { "edit", self.edit_rel, notYet("Edit screenshot") },
        { "comment", self.comment_rel, notYet("add comment") },
        { "trash", self.trash_rel, notYet("delete") },
    }
    for _, c in ipairs(controls) do
        local rect = self:abs(c[2])
        if pos:intersectWith(rect) then return self:press(c[1], rect, c[3]) end
    end
    return true
end

--- Opens the preview of a screenshot note.
function SnapPreview.open(ui, item)
    local preview = SnapPreview:new{ ui = ui, item = item }
    preview:show()
    return preview
end

return SnapPreview
