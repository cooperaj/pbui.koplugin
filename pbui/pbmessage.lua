--[[--
The firmware's standard messages: what's the same about its question dialogs and its info
message, and each of them. All lie over the page faded (`#80FFFFFF`), in a box centred
across the screen near its bottom, a theme icon on its left and the text beside it,
left-aligned, wrapping at a word or, for a word too long for a line, anywhere, centred
down the icon. The two questions have two buttons along the bottom, each half the box, in
capitals, a 1 px line above them and between them; the left one or Back closes the dialog
and calls its cancel, the right one closes it and calls its action; a tap elsewhere does
nothing.

- PbMessage.question{ text, on_yes, on_no }: NO | YES (or its own labels). Native (InkView's own dialog,
  which the reader's eraser calls from PenBridge), so not in any QML: its sizes are from
  the captures `eraser-dialog-comment`, `-two`, `-dict` and `-long` (1264x1680, dp 2.176),
  the same box in all four whatever the text. A box dp(497) by dp(238), its bottom dp(60)
  above the screen's, a dp(4.32) border rounded as the firmware's dialogs;
  `icon_question` dp(29) in and dp(46.5) down; the text (7.6 pt, capitals 27 px high
  against Body's 29, lines dp(19.3) apart) dp(50.5) right of it to dp(30) from the right,
  centred on the icon's middle (a longer text spreads above and below it); the buttons
  dp(54.7) high inside the border.
- PbMessage.notice{ text, icon, timeout }: the native notice (InkView's, as note mode's
  "Snapshot of the selected area is saved."): the question's box, width, border, bottom,
  icon and text, without buttons, as high as the icon and dp(46.5) above and below it;
  closes after timeout seconds (3 by default) or at a tap anywhere.
- PbMessage.confirm{ text, cancel_text, ok_text, on_ok, on_cancel }: CANCEL | OK by
  default. The shared controls' dialogs/ConfirmationDialog.qml (the dictionary's Delete
  note): a DialogContainer confirmationDialogWidth (dp(500)) wide, dialogBorderWidth
  (pixelsFromDesign(8)) border rounded pixelsFromDesign(14), "VerticalBottom": its bottom
  confirmationDialogVerticalOffset (defaultAppHeaderHeight, dp(55.46)) above the screen's;
  inside, the row dialogSidePadding (dp(30)) in from either side and pixelsFromDesign(60)
  above and below, `icon_question` then dp(30) then the text (Body); then DialogFooter: a
  line, the buttons dialogBottomButtonsHeight (dp(56)) high.
- PbMessage.info{ text or parts, icon, timeout }: the info message (the shared controls'
  dialogs/InfoMessage.qml). A box infoMessageWidth (dp(465)) wide and as high as its row
  and pixelsFromDesign(60) above and below it, dialogBorderWidth border, rounded
  pixelsFromDesign(14), its bottom infoMessageBottomOffset (dp(80)) up; the icon dp(30)
  in, the text (Body) dp(30) after it to dp(30) from the right. No buttons: it closes
  after timeout seconds (the firmware's 2 by default) or at a tap anywhere. icon is a name
  in ICONS. parts, in place of text, is a list of { text, bold = true } pieces (the
  firmware's message's <b>word</b>).

Any of them called with skippable = true is left out while Streamline interactions is on
(options.lua): a question or confirmation then goes straight to its YES / OK (on_yes,
on_ok), an info message isn't shown, and the call returns nil. Questions that guard
against losing something by accident (the eraser's) aren't skippable.

Further stock questions and messages use these (the Eraser plan lists those found).
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local CheckDialog = require("pbui/checkdialog")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Options = require("pbui/options")
local Theme = require("pbui/theme")

local dp = Theme.dp

-- The info message's icons (InfoMessage.Icons)
local ICONS = {
    information = "icon_information",
    done = "icon_done",
    question = "icon_question",
    warning = "icon_warning",
    error = "icon_error",
    wifi = "icon_wifi",
}

-- Text in pieces, some bold, wrapped at spaces into lines `width` wide (a word too wide
-- for a line on a line of its own). Has getSize, paintTo and free, as a TextBoxWidget.
local Parts = {}
Parts.__index = Parts

function Parts.new(parts, face, bold_face, width)
    local self = setmetatable({ words = {}, line_h = Theme.faceLineHeight(face) }, Parts)
    local space = Draw.textWidth(" ", face)
    local x, y, w = 0, 0, 0
    local spaced = false
    for _, part in ipairs(parts) do
        local f = part.bold and bold_face or face
        for lead, word in part.text:gmatch("(%s*)(%S+)") do
            local gap = (x > 0 and (spaced or lead ~= "")) and space or 0
            local ww = Draw.textWidth(word, f)
            if x > 0 and x + gap + ww > width then
                x, y, gap = 0, y + self.line_h, 0
            end
            table.insert(self.words, { text = word, face = f, x = x + gap, y = y })
            x = x + gap + ww
            w = math.max(w, x)
            spaced = false
        end
        if part.text:match("%s$") then spaced = true end
    end
    self.size = Geom:new{ w = math.min(w, width), h = y + self.line_h }
    return self
end

function Parts:getSize() return self.size end

function Parts:paintTo(bb, x, y)
    for _, word in ipairs(self.words) do
        local tw = TextWidget:new{ text = word.text, face = word.face }
        tw:paintTo(bb, x + word.x, y + word.y)
        tw:free()
    end
end

function Parts:free() end

-- What they all are: the fade, the box at the bottom, the icon and the text --------------

local Message = CheckDialog:extend{
    text = nil,
    parts = nil,
    icon = "icon_question",
}

--- Lays out the icon at (icon_x, icon_y) in the box and the text from icon's right +
--- gap to text_right, centred down the icon; returns the row's height
function Message:layoutRow(icon_x, icon_y, gap, text_right)
    local size = Icons.size(self.icon)
    self.icon_rel = Geom:new{ x = icon_x, y = icon_y, w = size.w, h = size.h }
    local tx = icon_x + size.w + gap
    local face = self:face()
    if self.parts then
        self.textbox = Parts.new(self.parts, face, self:face(true), text_right - tx)
    else
        local args = { text = self.text or "", face = face, width = text_right - tx }
        if self.line_pitch then args.line_height = self.line_pitch / face.size - 1 end
        self.textbox = TextBoxWidget:new(args)
    end
    local th = self.textbox:getSize().h
    self.text_rel = Geom:new{ x = tx, y = icon_y + math.floor((size.h - th) / 2), w = text_right - tx, h = th }
    return math.max(size.h, th)
end

--- A row whose height follows its text (the shared controls' RowLayout): the text and the
--- icon each centred down the taller of the two, the row `top` down
function Message:layoutGrowingRow(pad, top, gap, w)
    local row_h = self:layoutRow(pad, top, gap, w - pad)
    if self.text_rel.h > self.icon_rel.h then
        self.icon_rel.y = top + math.floor((row_h - self.icon_rel.h) / 2)
        self.text_rel.y = top
    end
    return row_h
end

--- The box, w by h, centred across, its bottom `bottom` above the screen's
function Message:place(sw, sh, w, h, bottom)
    self.dialog = Geom:new{ x = math.floor((sw - w) / 2), y = sh - bottom - h, w = w, h = h }
end

-- The text's face: the firmware's Body by default
function Message:face(bold)
    return Theme.face("body", bold)
end

function Message:paintRow(bb)
    Draw.icon(bb, self.icon, self:abs(self.icon_rel))
    local t = self:abs(self.text_rel)
    self.textbox:paintTo(bb, t.x, t.y)
end

function Message:freeContent()
    if self.textbox then self.textbox:free() end
end

-- Two buttons along the bottom: cancel on the left, the action on the right --------------

local Ask = Message:extend{
    icon = "icon_question",
}

function Ask:init()
    CheckDialog.init(self)
    self:keys{ Cancel = "Back" }
end

--- The buttons `bh` high from `by` down, between `inset` from either side, split at the
--- middle of the box
function Ask:layoutButtons(w, by, bh, inset, labels)
    local mid = math.floor(w / 2)
    self.buttons_y, self.mid_x = by, mid
    self.cells = {
        { id = "cancel", label = labels[1], rel = Geom:new{ x = inset, y = by, w = mid - inset, h = bh } },
        { id = "ok", label = labels[2], rel = Geom:new{ x = mid + 1, y = by, w = w - inset - mid - 1, h = bh } },
    }
end

function Ask:paintTo(bb)
    self:paintFade(bb)
    local d = self.dialog
    Draw.dialogFrame(bb, d, self.border, self.radius)
    self:paintRow(bb)
    -- A line above the buttons, from border to border, and one between them
    Draw.fill(bb, d.x + self.border, d.y + self.buttons_y - 1, d.w - 2 * self.border, 1, Theme.BLACK)
    Draw.fill(bb, d.x + self.mid_x, d.y + self.buttons_y, 1, d.h - self.buttons_y - self.border, Theme.BLACK)
    local face = self:face()
    for _, c in ipairs(self.cells) do
        local r = self:abs(c.rel)
        Draw.text(bb, c.label:upper(), face, r, "center")
        if self.pressed == c.id then Draw.invertRegion(bb, r.x, r.y, r.w, r.h) end
    end
end

function Ask:choose(id)
    self:onClose()
    local action = id == "ok" and self.on_ok or self.on_cancel
    if action then action() end
end

function Ask:onTap(_, ges)
    for _, c in ipairs(self.cells) do
        local r = self:abs(c.rel)
        if ges.pos:intersectWith(r) then
            return self:press(c.id, r, function() self:choose(c.id) end)
        end
    end
    return true
end

function Ask:onCancel()
    self:choose("cancel")
    return true
end

-- The native question: NO | YES -----------------------------------------------------------

local Question = Ask:extend{
    name = "pbui_question",
    -- Lines dp(19.3) apart, as the captures' (42 px)
    line_pitch = dp(19.3),
}

-- A little smaller than Body: 7.6 pt from the captures
function Question:face(bold)
    return Theme.facePoints(7.6, bold)
end

function Question:layout(sw, sh)
    local w, h = dp(497), dp(238)
    self.border = dp(4.32)
    self:layoutRow(dp(29), dp(46.5), dp(50.5), w - dp(30))
    local bh = dp(54.7)
    self:layoutButtons(w, h - self.border - bh, bh, self.border, { self.no_text or _("No"), self.yes_text or _("Yes") })
    self:place(sw, sh, w, h, dp(60))
end

-- The native notice: the question's box without buttons, gone after a while -------------
-- Capture `snapmsg` (note mode's ✓, "Snapshot of the selected area is saved.", caught in
-- a run of screen grabs): the question's width, border, bottom, icon and text places and
-- face; as high as the icon and dp(46.5) above and below it (389 px), on screen about 3
-- seconds.

local Notice = Message:extend{
    name = "pbui_notice",
    icon = "icon_information",
    line_pitch = Question.line_pitch,
    timeout = 3,
}
Notice.face = Question.face

function Notice:init()
    CheckDialog.init(self)
    self.autohide = function() self:onClose() end
    UIManager:scheduleIn(self.timeout, self.autohide)
end

function Notice:layout(sw, sh)
    local w = dp(497)
    self.border = dp(4.32)
    local top = dp(46.5)
    local row_h = self:layoutGrowingRow(dp(29), top, dp(50.5), w + dp(29) - dp(30))
    self:place(sw, sh, w, row_h + 2 * top, dp(60))
end

function Notice:paintTo(bb)
    self:paintFade(bb)
    Draw.dialogFrame(bb, self.dialog, self.border)
    self:paintRow(bb)
end

function Notice:onTap()
    return self:onClose()
end

function Notice:onClose()
    UIManager:unschedule(self.autohide)
    return CheckDialog.onClose(self)
end

-- The shared controls' ConfirmationDialog: CANCEL | OK ----------------------------------

local Confirm = Ask:extend{
    name = "pbui_confirm",
    cancel_text = nil,
    ok_text = nil,
}

function Confirm:layout(sw, sh)
    local w = dp(500)
    local border = Theme.fromDesign(8)
    self.border, self.radius = border, Theme.fromDesign(14)
    local top = Theme.fromDesign(60)
    local inner_w = w - 2 * border
    local row_h = self:layoutGrowingRow(dp(30), top, dp(30), inner_w)
    -- The content's row from inside the border, no taller than the firmware lets it be
    local content_h = math.min(row_h + 2 * top, sh - 2 * Theme.fromDesign(112))
    self.icon_rel.x, self.text_rel.x = self.icon_rel.x + border, self.text_rel.x + border
    self.icon_rel.y, self.text_rel.y = self.icon_rel.y + border, self.text_rel.y + border
    local bh = dp(56)
    local by = border + content_h + 1
    self:layoutButtons(w, by, bh, border, { self.cancel_text or _("Cancel"), self.ok_text or _("OK") })
    self:place(sw, sh, w, by + bh + border, dp(55.46))
end

-- The info message ----------------------------------------------------------------------

local Info = Message:extend{
    name = "pbui_info",
    icon = "icon_information",
    -- Seconds until it closes by itself (InfoMessage's autohideInterval)
    timeout = 2,
}

function Info:init()
    CheckDialog.init(self)
    self.autohide = function() self:onClose() end
    UIManager:scheduleIn(self.timeout, self.autohide)
end

function Info:layout(sw, sh)
    local w = dp(465)
    self.border, self.radius = Theme.fromDesign(8), Theme.fromDesign(14)
    local top = Theme.fromDesign(60)
    local row_h = self:layoutGrowingRow(dp(30), top, dp(30), w)
    -- No taller than the firmware lets it be before it scrolls; beyond, the text is cut
    local h = math.min(row_h + 2 * top, sh - 2 * Theme.fromDesign(112))
    self:place(sw, sh, w, h, dp(80))
end

function Info:paintTo(bb)
    self:paintFade(bb)
    Draw.dialogFrame(bb, self.dialog, self.border, self.radius)
    self:paintRow(bb)
end

function Info:onTap()
    return self:onClose()
end

function Info:onClose()
    UIManager:unschedule(self.autohide)
    return CheckDialog.onClose(self)
end

-- The calls -----------------------------------------------------------------------------

local PbMessage = {
    ICONS = ICONS,
    Question = Question,
    Notice = Notice,
    Confirm = Confirm,
    Info = Info,
}

local function show(class, args, skippable)
    if skippable and Options.streamline() then
        if args.on_ok then args.on_ok() end
        return nil
    end
    local m = class:new(args)
    m:show()
    return m
end

--- The native question, shown: { text, on_yes, on_no, skippable, no_text, yes_text }. Its
--- buttons NO | YES unless no_text / yes_text say otherwise (CANCEL | OK for a note's
--- deletes: captures `dict-icon-delete-note`, `dict-icon-delete-context`).
function PbMessage.question(args)
    return show(Question, {
        text = args.text, on_ok = args.on_yes, on_cancel = args.on_no,
        no_text = args.no_text, yes_text = args.yes_text,
    }, args.skippable)
end

--- The native notice, shown: { text, icon (a name in ICONS, "information" by default),
--- timeout (seconds, 3 by default), skippable }
function PbMessage.notice(args)
    local copy = {}
    for k, v in pairs(args) do copy[k] = v end
    copy.icon = ICONS[args.icon or "information"] or args.icon
    return show(Notice, copy, args.skippable)
end

--- The shared controls' confirmation, CANCEL | OK, shown: { text, cancel_text, ok_text,
--- on_ok, on_cancel, skippable }
function PbMessage.confirm(args)
    return show(Confirm, args, args.skippable)
end

--- The info message, shown: { text or parts, icon (a name in ICONS, "information" by
--- default), timeout (seconds, 2 by default), skippable }
function PbMessage.info(args)
    local copy = {}
    for k, v in pairs(args) do copy[k] = v end
    copy.icon = ICONS[args.icon or "information"] or args.icon
    return show(Info, copy, args.skippable)
end

return PbMessage
