--[[--
The firmware's standard messages: what's the same about its question dialogs and its info
message, and each of them. All lie over the page faded (`#80FFFFFF`), in a box centred
across the screen near its bottom, a theme icon on its left and the text beside it,
left-aligned, wrapping at a word or, for a word too long for a line, anywhere, centred
down the icon. The two questions have two buttons along the bottom, each half the box, in
capitals, a 1 px line above them and between them (buttonrow.lua); the left one or Back
closes the dialog and calls its cancel, the right one closes it and calls its action; a
tap elsewhere does nothing.

- PbMessage.question{ text, on_yes, on_no }: NO | YES (or its own labels). Native (InkView's own
  dialog, which the reader's eraser calls from PenBridge), so not in any QML: its sizes are from the
  captures `eraser-dialog-comment`, `-two`, `-dict` and `-long` (1264x1680, dp 2.176), the same box
  in all four whatever the text. A box dp(497) by dp(238), its bottom dp(60) above the screen's, a
  dp(4.32) border rounded as the firmware's dialogs; `icon_question` dp(29) in and dp(46.5) down;
  the text (7.6 pt, capitals 27 px high against Body's 29, lines dp(19.3) apart) dp(50.5) right of
  it to dp(30) from the right, centred on the icon's middle (a longer text spreads above and below
  it); the buttons dp(54.7) high inside the border.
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

Where they're used (the stock reader's, caught by screen grabs while acting on it):
- question: the eraser's (never skipped), Delete note and Delete context (CANCEL | OK);
- notice: a new screenshot saved; a search with nothing found (`search-no-results-stock`,
  in KOReader's words: the firmware's "Unable to find anything on your request" is poor
  English);
- confirm: the dictionary panel's remove marker;
- info: a translation saved to the notes; Copy all (the comment dialog's ···) and Copy (the
  dictionary's ··· More), which the firmware hasn't, in its look.

The firmware shows nothing where KOReader would after choosing a dictionary, or after the
dictionary's marker with no word selected; pbui shows nothing too. KOReader's own messages
kept on purpose: "Searching…" (the firmware's hourglass, not done yet), "Not available
yet." (pbui's), the JIT guard's warning and the system fonts offer (KOReader matters), and
a setting's help on the Settings screen (KOReader's help text).

Further stock questions and messages use these (the Eraser plan lists those found).
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local ButtonRow = require("pbui/widgets/buttonrow")
local CheckDialog = require("pbui/widgets/checkdialog")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Options = require("pbui/base/options")
local Theme = require("pbui/base/theme")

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
    for _index, part in ipairs(parts) do
        local part_face = part.bold and bold_face or face
        for lead, word in part.text:gmatch("(%s*)(%S+)") do
            local gap = (x > 0 and (spaced or lead ~= "")) and space or 0
            local word_w = Draw.textWidth(word, part_face)
            if x > 0 and x + gap + word_w > width then
                x, y, gap = 0, y + self.line_h, 0
            end
            table.insert(self.words, { text = word, face = part_face, x = x + gap, y = y })
            x = x + gap + word_w
            w = math.max(w, x)
            spaced = false
        end
        if part.text:match("%s$") then spaced = true end
    end
    self.size = Geom:new { w = math.min(w, width), h = y + self.line_h }
    return self
end

function Parts:getSize()
    return self.size
end

function Parts:paintTo(bb, x, y)
    for _index, word in ipairs(self.words) do
        local tw = TextWidget:new { text = word.text, face = word.face }
        tw:paintTo(bb, x + word.x, y + word.y)
        tw:free()
    end
end

function Parts:free() end

-- What they all are: the fade, the box at the bottom, the icon and the text --------------

local Message = CheckDialog:extend {
    text = nil,
    parts = nil,
    icon = "icon_question",
}

--- Lays out the icon at (icon_x, icon_y) in the box and the text from icon's right +
--- gap to text_right, centred down the icon; returns the row's height
function Message:layoutRow(icon_x, icon_y, gap, text_right)
    local size = Icons.size(self.icon)
    self.icon_rel = Geom:new { x = icon_x, y = icon_y, w = size.w, h = size.h }
    local text_x = icon_x + size.w + gap
    local face = self:face()
    if self.parts then
        self.textbox = Parts.new(self.parts, face, self:face(true), text_right - text_x)
    else
        local args = { text = self.text or "", face = face, width = text_right - text_x }
        if self.line_pitch then args.line_height = self.line_pitch / face.size - 1 end
        self.textbox = TextBoxWidget:new(args)
    end
    local text_h = self.textbox:getSize().h
    self.text_rel = Geom:new {
        x = text_x,
        y = icon_y + math.floor((size.h - text_h) / 2),
        w = text_right - text_x,
        h = text_h,
    }
    return math.max(size.h, text_h)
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
function Message:place(screen_w, screen_h, w, h, bottom)
    self.dialog =
        Geom:new { x = math.floor((screen_w - w) / 2), y = screen_h - bottom - h, w = w, h = h }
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

-- Gone after a while: the notice and the info message ----------------------------------

-- Closes itself `timeout` seconds after it's shown, or at a tap anywhere; no buttons
local Timed = Message:extend {
    timeout = 2,
}

function Timed:init()
    CheckDialog.init(self)
    self.autohide = function()
        self:onClose()
    end
    UIManager:scheduleIn(self.timeout, self.autohide)
end

function Timed:paintTo(bb)
    self:paintFade(bb)
    Draw.dialogFrame(bb, self.dialog, self.border, self.radius)
    self:paintRow(bb)
end

function Timed:onTap()
    return self:onClose()
end

function Timed:onClose()
    UIManager:unschedule(self.autohide)
    return CheckDialog.onClose(self)
end

-- Two buttons along the bottom: cancel on the left, the action on the right --------------

local Ask = Message:extend {
    icon = "icon_question",
}

function Ask:init()
    CheckDialog.init(self)
    self:keys { Cancel = "Back" }
end

--- The buttons (buttonrow.lua) `bh` high from `by` down, inside a border `inset` thick,
--- meeting at the middle of the box
function Ask:layoutButtons(w, buttons_y, buttons_h, inset, labels)
    if self.buttons then self.buttons:free() end
    self.buttons = ButtonRow.new {
        w = w,
        border = inset,
        y = buttons_y - 1,
        labels = labels,
        face = self:face(),
        min_h = buttons_h,
    }
    self.cells = self.buttons.cells
    self.buttons_y, self.mid_x = buttons_y, self.cells[2].rel.x - 1
end

function Ask:paintTo(bb)
    self:paintFade(bb)
    local d = self.dialog
    Draw.dialogFrame(bb, d, self.border, self.radius)
    self:paintRow(bb)
    self.buttons:paint(bb, d, self.pressed)
end

function Ask:freeContent()
    Message.freeContent(self)
    if self.buttons then self.buttons:free() end
    self.buttons = nil
end

--- The left button (cancel) or the right (the action): the dialog closed, then its call
function Ask:choose(i)
    self:onClose()
    local action = i == 2 and self.on_ok or self.on_cancel
    if action then action() end
end

-- Cancel, then the action
function Ask:layoutTargets()
    self.targets = {}
    for i = 1, #self.cells do
        self.targets[i] = {
            id = i,
            rect = self.buttons:rect(self.dialog, i),
            action = function()
                self:choose(i)
            end,
        }
    end
end

function Ask:onCancel()
    self:choose(1)
    return true
end

-- The native question: NO | YES -----------------------------------------------------------

local Question = Ask:extend {
    name = "pbui_question",
    -- Lines dp(19.3) apart, as the captures' (42 px)
    line_pitch = dp(19.3),
}

-- A little smaller than Body: 7.6 pt from the captures
function Question:face(bold)
    return Theme.facePoints(7.6, bold)
end

function Question:layout(screen_w, screen_h)
    local w, h = dp(497), dp(238)
    self.border = dp(4.32)
    self:layoutRow(dp(29), dp(46.5), dp(50.5), w - dp(30))
    local buttons_h = dp(54.7)
    self:layoutButtons(
        w,
        h - self.border - buttons_h,
        buttons_h,
        self.border,
        { self.no_text or _("No"), self.yes_text or _("Yes") }
    )
    self:place(screen_w, screen_h, w, h, dp(60))
end

-- The native notice: the question's box without buttons, gone after a while -------------
-- Capture `snapmsg` (note mode's ✓, "Snapshot of the selected area is saved.", caught in
-- a run of screen grabs): the question's width, border, bottom, icon and text places and
-- face; as high as the icon and dp(46.5) above and below it (389 px), on screen about 3
-- seconds.

local Notice = Timed:extend {
    name = "pbui_notice",
    icon = "icon_information",
    line_pitch = Question.line_pitch,
    timeout = 3,
}
Notice.face = Question.face

function Notice:layout(screen_w, screen_h)
    local w = dp(497)
    self.border = dp(4.32)
    local top = dp(46.5)
    local row_h = self:layoutGrowingRow(dp(29), top, dp(50.5), w + dp(29) - dp(30))
    self:place(screen_w, screen_h, w, row_h + 2 * top, dp(60))
end

-- The shared controls' ConfirmationDialog: CANCEL | OK ----------------------------------

local Confirm = Ask:extend {
    name = "pbui_confirm",
    cancel_text = nil,
    ok_text = nil,
}

function Confirm:layout(screen_w, screen_h)
    local w = dp(500)
    local border = Theme.fromDesign(8)
    self.border, self.radius = border, Theme.fromDesign(14)
    local top = Theme.fromDesign(60)
    local inner_w = w - 2 * border
    local row_h = self:layoutGrowingRow(dp(30), top, dp(30), inner_w)
    -- The content's row from inside the border, no taller than the firmware lets it be
    local content_h = math.min(row_h + 2 * top, screen_h - 2 * Theme.fromDesign(112))
    self.icon_rel.x, self.text_rel.x = self.icon_rel.x + border, self.text_rel.x + border
    self.icon_rel.y, self.text_rel.y = self.icon_rel.y + border, self.text_rel.y + border
    local buttons_h = dp(56)
    local buttons_y = border + content_h + 1
    self:layoutButtons(
        w,
        buttons_y,
        buttons_h,
        border,
        { self.cancel_text or _("Cancel"), self.ok_text or _("OK") }
    )
    self:place(screen_w, screen_h, w, buttons_y + buttons_h + border, dp(55.46))
end

-- The info message ----------------------------------------------------------------------

local Info = Timed:extend {
    name = "pbui_info",
    icon = "icon_information",
    -- Seconds until it closes by itself (InfoMessage's autohideInterval)
    timeout = 2,
}

function Info:layout(screen_w, screen_h)
    local w = dp(465)
    self.border, self.radius = Theme.fromDesign(8), Theme.fromDesign(14)
    local top = Theme.fromDesign(60)
    local row_h = self:layoutGrowingRow(dp(30), top, dp(30), w)
    -- No taller than the firmware lets it be before it scrolls; beyond, the text is cut
    local h = math.min(row_h + 2 * top, screen_h - 2 * Theme.fromDesign(112))
    self:place(screen_w, screen_h, w, h, dp(80))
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
        text = args.text,
        on_ok = args.on_yes,
        on_cancel = args.on_no,
        no_text = args.no_text,
        yes_text = args.yes_text,
    }, args.skippable)
end

-- A timed message's args, its icon named in ICONS made the theme's
local function withIcon(args)
    local copy = {}
    for k, v in pairs(args) do
        copy[k] = v
    end
    copy.icon = ICONS[args.icon or "information"] or args.icon
    return copy
end

--- The native notice, shown: { text, icon (a name in ICONS, "information" by default),
--- timeout (seconds, 3 by default), skippable }
function PbMessage.notice(args)
    return show(Notice, withIcon(args), args.skippable)
end

--- The shared controls' confirmation, CANCEL | OK, shown: { text, cancel_text, ok_text,
--- on_ok, on_cancel, skippable }
function PbMessage.confirm(args)
    return show(Confirm, args, args.skippable)
end

--- The info message, shown: { text or parts, icon (a name in ICONS, "information" by
--- default), timeout (seconds, 2 by default), skippable }
function PbMessage.info(args)
    return show(Info, withIcon(args), args.skippable)
end

return PbMessage
