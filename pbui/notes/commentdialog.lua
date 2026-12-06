--[[--
The firmware's comment dialog (reader-qml/notes/NotesViewComment.qml, the
`stock-comment-view` capture), from the selection popup's comment button: over the page
faded (#80FFFFFF), above the keyboard, a frame dp(459) wide with the firmware's dialog
border (dp(4.32), rounded):

- dp(20) down, "Comments" in BodySBold dp(22) in, × dp(13) from the right; a line dp(13)
  in from either side, after two line heights;
- dp(13) down, a box dp(25.6) in from either side, a 1 px border, dp(197) high (dp(157) with
  the status bar), the text BodyL with separatorSideOffset (dp(18)) around it;
- on colour screens, dp(13) down, the four highlight colours (ColorPalette.qml, as the
  selection popup's), the highlight's ringed; after them (the plugin's own) ···, KOReader's
  extras from its note editor and text box in the firmware's popup menu: paste the
  highlighted text, paste, copy all, delete all, undo the last deletion;
- dp(13) down, the buttons across the bottom, dp(55.5) high, in Heading5 (8.16 pt,
  capitals), split by a line: CANCEL | SAVE for a new comment, DELETE | SAVE for one being
  edited. SAVE is grey until the text or colour is changed, and while there's no text.

Its frame's bottom is dp(20) above the keyboard (frame_keyboard_offset; dp(13.33) with the
status bar).

In landscape, as the QML has it: the frame dp(669) wide and dp(8) above the keyboard (0 with
the status bar); the box dp(105) high (dp(60) with the status bar), and taller by the
firmware keyboard's suggestions strip, left out of the plugin's, the text dp(13.3) in at
the sides and dp(14.4) (dp(10.66)) at the top and bottom; the colours a 2 x 2 grid to the
box's right, dp(25.6) from the frame's edge and centred on the box, which ends where they
begin. ··· sits between the box and the colours, centred on the box. A tap beside it does nothing; ×
closes it as CANCEL does.

The keyboard is KOReader's, drawn as the firmware's (keyboard.lua).

Its states, as the firmware's (`state`, the QML's names; notedialogs.lua opens each):
- Create and Edit: a comment, titled Comments; CANCEL | SAVE for a new one, DELETE | SAVE
  for one being edited (whichever state, an empty text is a new one);
- EditTranslation, EditContext: a dictionary note's part (dictnote.lua), titled Edit
  saved translation, Edit context; otherwise as Edit;
- View, ViewTranslation (the `note-icon-tap` and `dict-note-icon-tap` captures, from a
  note's margin icon): the same frame, where it would be above the keyboard, but no
  keyboard, colours or ···; the text read-only, in a box without a border (View, titled
  Comments) or with one (ViewTranslation, Saved translation); DELETE | EDIT, EDIT
  opening the editing form (on_edit).
]]

local Device = require("device")
local Geom = require("ui/geometry")
local InputText = require("ui/widget/inputtext")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local Choice = require("pbui/widgets/choice")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Keyboard = require("pbui/widgets/keyboard")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Patch = require("pbui/base/patch")
local PbMessage = require("pbui/widgets/pbmessage")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

-- NotesViewComment.qml's states: the title, whether it's only shown (view: DELETE | EDIT,
-- no keyboard or colours), and whether the text's box has a border
local STATES = {
    Create = { title = _("Comments"), border = true },
    Edit = { title = _("Comments"), border = true },
    EditTranslation = { title = _("Edit saved translation"), border = true },
    EditContext = { title = _("Edit context"), border = true },
    View = { title = _("Comments"), view = true, border = false },
    ViewTranslation = { title = _("Saved translation"), view = true, border = true },
}

local CommentDialog = Overlay:extend {
    name = "pbui_comment_dialog",
    -- Gets taps beside the keyboard, as KOReader's input dialogs do
    is_always_active = true,
    -- One of STATES
    state = "Create",
    -- The text so far
    text = "",
    -- The highlight colours, by KOReader's names, the one chosen, and how to paint one
    colors = nil,
    color = nil,
    paint_color = nil,
    -- The highlighted text, for ···'s "Paste highlighted text"
    highlighted_text = nil,
    -- Called with the text and the colour chosen
    on_save = nil,
    -- Called for DELETE
    on_delete = nil,
    -- Called for CANCEL, ×, or Back
    on_cancel = nil,
    -- Viewing: called for EDIT
    on_edit = nil,
}

function CommentDialog:init()
    local state_def = STATES[self.state] or STATES.Create
    self.state_def = state_def
    -- Only shown; or edited, an existing text (DELETE in place of CANCEL)
    self.viewing = state_def.view == true
    self.editing = not self.viewing and (self.text or "") ~= ""
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    self:keys { Close = "Back" }
    local status = Options.statusBar()
    local landscape = screen_w > screen_h
    self.landscape = landscape
    self.border = dp(4.32)
    self.fw = math.min(screen_w - dp(16), landscape and dp(669) or dp(459))
    self.box_x = dp(25.6)
    self.show_colors = Device:hasColorScreen() and self.colors ~= nil and not self.viewing
    -- The colours' cells (ColorPalette.qml): a row of them, or 2 x 2 in landscape
    local button_size = dp(50.13)
    self.cell_w, self.cell_h = button_size + 2 * dp(10.66), button_size + 2 * dp(8.53)
    self.more = Icons.size("more")
    self.more_gap = dp(10.66)
    if landscape then
        -- The box ends where ··· and the colours begin
        local right = self.viewing and self.box_x or self.box_x + self.more_gap + self.more.w
        if self.show_colors then right = right + 2 * math.floor(self.cell_w) end
        self.box_w = self.fw - self.box_x - right
        -- The firmware's, and the height of its keyboard's suggestions strip, which the
        -- plugin's keyboard leaves out: the frame's top stays where the firmware's is
        self.box_h = (status and dp(60) or dp(105)) + dp(Keyboard.STRIP)
        self.keyboard_gap = status and 0 or dp(8)
    else
        self.box_w = self.fw - 2 * self.box_x
        self.box_h = status and dp(157) or dp(197)
        self.keyboard_gap = status and dp(13.33) or dp(20)
    end
    self.initial_text, self.initial_color = self.text or "", self.color
    -- The text's padding: separatorSideOffset; in landscape dp(13.3) at the sides and
    -- dp(14.4) (dp(10.66) with the status bar) above and below. InputText takes one
    -- padding, the sides'; the text is moved down by the difference (pad_shift)
    local pad = landscape and dp(13.3) or dp(18)
    local pad_v = landscape and (status and dp(10.66) or dp(14.4)) or pad
    self.pad_shift = pad_v - pad
    self.input = InputText:new {
        text = self.text or "",
        face = Theme.face("body_large"),
        -- The text's own size: InputText puts its padding outside it. Longer text scrolls
        -- in the box by line; its scroll bar is the firmware's (below). A drag scrolls it
        -- here (onPan): KOReader's own pan scrolling waits for the finger to lift, and only
        -- inside the text
        width = self.box_w - 2 - 2 * pad,
        height = self.box_h - 2 - 2 * pad_v,
        padding = pad,
        bordersize = 0,
        margin = 0,
        focused = not self.viewing,
        scroll = true,
        allow_newline = true,
        parent = self,
        edit_callback = function()
            self:changed()
        end,
        scroll_callback = function()
            self:scrolled()
        end,
    }
    -- Viewing, the text box isn't a child: its taps would bring up the keyboard
    if not self.viewing then
        self[1] = self.input
        self:delayClipboard()
    end
    self:layout()
    self:listen { "tap", "pan", "pan_release", "hold_pan", "hold_release" }
end

-- Laid out from the frame's top, then placed above the keyboard
function CommentDialog:layout()
    local close = Icons.size("close")
    local y = dp(20)
    self.close_rel = Geom:new { x = self.fw - dp(13) - close.w, y = y, w = close.w, h = close.h }
    self.title_rel = Geom:new { x = dp(22), y = y, w = self.close_rel.x - dp(22), h = close.h }
    y = y + close.h + 2 -- 2 * minimalLineHeight, in pixels
    self.line_y = y
    y = y + 1 + dp(13)
    self.box_rel = Geom:new { x = self.box_x, y = y, w = self.box_w, h = self.box_h }
    local cell_w, cell_h, more, gap = self.cell_w, self.cell_h, self.more, self.more_gap
    local color_count = self.show_colors and #self.colors or 0
    self.cells = nil
    if self.viewing then
        -- No colours or ···: the buttons follow the box
        self.more_rel = nil
        y = y + self.box_h + dp(13)
    elseif self.landscape then
        -- ··· and the 2 x 2 colours to the box's right, centred on it (the grid is taller
        -- than the box, as in the firmware)
        local box = self.box_rel
        local mid = box.y + math.floor(box.h / 2)
        self.more_rel = Geom:new {
            x = box.x + box.w + gap,
            y = mid - math.floor(more.h / 2),
            w = more.w,
            h = more.h,
        }
        if color_count > 0 then
            local grid_x = self.fw - self.box_x - 2 * math.floor(cell_w)
            local grid_y = mid - math.floor(cell_h)
            self.cells = {}
            for i, name in ipairs(self.colors) do
                local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
                self.cells[i] = {
                    name = name,
                    rel = Geom:new {
                        x = grid_x + col * math.floor(cell_w),
                        y = grid_y + row * math.floor(cell_h),
                        w = math.floor(cell_w),
                        h = math.floor(cell_h),
                    },
                }
            end
        end
        y = y + self.box_h + dp(13)
    else
        -- The colours (on colour screens) and ···, centred together on one row
        y = y + self.box_h + dp(13)
        local row_w = color_count * cell_w + (color_count > 0 and gap or 0) + more.w
        local x0 = math.floor((self.fw - row_w) / 2)
        if color_count > 0 then
            self.cells = {}
            for i, name in ipairs(self.colors) do
                self.cells[i] = {
                    name = name,
                    rel = Geom:new {
                        x = x0 + math.floor((i - 1) * cell_w),
                        y = y,
                        w = math.floor(cell_w),
                        h = math.floor(cell_h),
                    },
                }
            end
        end
        self.more_rel = Geom:new {
            x = math.floor(x0 + color_count * cell_w + (color_count > 0 and gap or 0)),
            y = y + math.floor((cell_h - more.h) / 2),
            w = more.w,
            h = more.h,
        }
        y = y + math.floor(cell_h) + dp(13)
    end
    local inner_w = self.fw - 2 * self.border
    local half = math.floor(inner_w / 2 + 0.5)
    self.buttons_y = y
    self.left_rel = Geom:new { x = self.border, y = y, w = half, h = dp(55.5) }
    self.right_rel = Geom:new { x = self.border + half, y = y, w = inner_w - half, h = dp(55.5) }
    y = y + dp(55.5) + self.border
    self.fh = y - 1
    self:place()
end

function CommentDialog:place()
    local keyboard = self.input:getKeyboardDimen()
    local kb_top = (keyboard and keyboard.h > 0) and (self.dimen.h - keyboard.h) or self.dimen.h
    local frame_y = math.max(dp(8), kb_top - self.keyboard_gap - self.fh)
    self.frame = Geom:new {
        x = math.floor((self.dimen.w - self.fw) / 2),
        y = frame_y,
        w = self.fw,
        h = self.fh,
    }
    local b = self:abs(self.box_rel)
    self.input_pos = { x = b.x + 1, y = b.y + 1 + self.pad_shift }
    self.input.dimen = Geom:new { x = b.x + 1, y = b.y + 1, w = self.box_w - 2, h = self.box_h - 2 }
    self:layoutTargets()
end

-- A rect grown by pad on every side: the cell a tap on a small icon answers across
local function padded(r, pad)
    return Geom:new { x = r.x - pad, y = r.y - pad, w = r.w + 2 * pad, h = r.h + 2 * pad }
end

-- What a tap takes, where the frame has been placed, in the order they're tried: ×, the left
-- button, the right (EDIT, or SAVE while there's something to save), ···, the colours (which
-- show no press). × and ··· answer dp(10) beyond the icon.
function CommentDialog:layoutTargets()
    local close, left, right =
        self:abs(self.close_rel), self:abs(self.left_rel), self:abs(self.right_rel)
    local targets = {
        {
            id = "close",
            rect = close,
            hit = padded(close, dp(10)),
            action = function()
                self:onClose()
            end,
        },
        {
            id = "left",
            rect = left,
            action = function()
                if self.editing or self.viewing then
                    self:close()
                    if self.on_delete then self.on_delete() end
                else
                    self:onClose()
                end
            end,
        },
    }
    if self.viewing then
        table.insert(targets, {
            id = "right",
            rect = right,
            action = function()
                self:close()
                if self.on_edit then self.on_edit() end
            end,
        })
    else
        table.insert(targets, {
            id = "right",
            rect = right,
            enabled = function()
                return self:canSave()
            end,
            action = function()
                local text = self.input:getText()
                self:close()
                self.on_save(text, self.color)
            end,
        })
    end
    if self.more_rel then
        local more = self:abs(self.more_rel)
        table.insert(targets, {
            id = "more",
            rect = more,
            hit = padded(more, dp(10)),
            action = function()
                UIManager:setDirty(self, function()
                    return "ui", more
                end)
                self:showMore()
            end,
        })
    end
    for _i, cell in ipairs(self.cells or {}) do
        table.insert(targets, {
            rect = self:abs(cell.rel),
            plain = true,
            action = function()
                self.color = cell.name
                UIManager:setDirty(self, function()
                    return "ui", self.frame
                end)
            end,
        })
    end
    self.targets = targets
end

function CommentDialog:abs(r)
    return Geom:new { x = self.frame.x + r.x, y = self.frame.y + r.y, w = r.w, h = r.h }
end

-- Where the text's scroll bar runs: inside the box's 1 px border, at its right, with the
-- same gap above its bottom border as below its top (dp(2.16)): ending on the border, the
-- bar looked tight against it on the device
function CommentDialog:barTrack()
    local b = self:abs(self.box_rel)
    local w = dp(4.31)
    local top = b.y + 1 + dp(2.16)
    local bottom = b.y + b.h - 1 - dp(2.16)
    return Geom:new { x = b.x + b.w - 1 - 2 * w, y = top, w = w, h = bottom - top }
end

-- The text scrolled: KOReader refreshes its own scroll bar's column, so the bar's track at
-- the box's edge is refreshed here too
function CommentDialog:scrolled()
    if not self.frame then return end
    local track = self:barTrack()
    UIManager:setDirty(self, function()
        return "ui", track
    end)
end

function CommentDialog:title()
    return self.state_def.title
end

function CommentDialog:canSave()
    local text = self.input:getText() or ""
    if not text:match("%S") then return false end
    return text ~= self.initial_text or self.color ~= self.initial_color
end

function CommentDialog:changed()
    if not self.frame then return end -- the text box's first call, before it's laid out
    local r = self:abs(self.right_rel)
    UIManager:setDirty(self, function()
        return "ui", r
    end)
end

function CommentDialog:paintButton(bb, rel, text, enabled, pressed)
    local r = self:abs(rel)
    if pressed then Draw.fill(bb, r.x, r.y, r.w, r.h, Theme.BLACK) end
    local color = pressed and Theme.WHITE or (enabled and Theme.BLACK or Theme.GREY)
    Draw.text(bb, text:upper(), Theme.facePoints(8.16), r, nil, color)
end

function CommentDialog:paintTo(bb)
    if not self.faded then
        Draw.lighten(bb, 0, 0, self.dimen.w, self.dimen.h, 0.5)
        self.faded = true
    end
    local frame = self.frame
    local border = self.border
    Draw.dialogFrame(bb, frame, border)
    Draw.text(bb, self:title(), Theme.face("body_small", true), self:abs(self.title_rel), "left")
    Draw.icon(bb, self.pressed == "close" and "close_inv" or "close", self:abs(self.close_rel))
    Draw.fill(bb, frame.x + dp(13), frame.y + self.line_y, frame.w - 2 * dp(13), 1, Theme.BLACK)
    local box = self:abs(self.box_rel)
    -- KOReader's scroll bar (a framed box) gives way to the firmware's: a thin black bar,
    -- its length the share of the text in sight, as the lists' (dragscroll.lua). Placed as
    -- ScrollBar.qml places it on the text: dp(4.31) wide, dp(4.31) in from the box's right
    -- edge, from dp(2.16) below its top to as far above its bottom (barTrack), not in
    -- KOReader's column inside the text's padding. scrolled() refreshes it there
    local text_widget = self.input.text_widget
    local scroll_bar = text_widget and text_widget.v_scroll_bar
    local overflow = scroll_bar and scroll_bar.enable
    if scroll_bar then scroll_bar.enable = false end
    self.input:paintTo(bb, self.input_pos.x, self.input_pos.y)
    if scroll_bar then scroll_bar.enable = overflow end
    if self.state_def.border then bb:paintBorder(box.x, box.y, box.w, box.h, 1, Theme.BLACK) end
    if overflow and text_widget.text_widget and text_widget.text_widget.getVisibleHeightRatios then
        -- Scrolled to a last page that's only partly filled, KOReader's share in sight runs
        -- past the text's end (high > 1: a page of lines from the top one), which put the
        -- bar below the box on the device. Capped at the end, and the bar kept in its track
        local low, high = text_widget.text_widget:getVisibleHeightRatios()
        high = math.min(1, high)
        local track = self:barTrack()
        local bar_h = math.min(track.h, math.max(dp(25), math.floor(track.h * (high - low))))
        local at = 1 - (high - low) > 0 and math.min(1, math.max(0, low / (1 - (high - low)))) or 0
        local bar_y = track.y + math.floor((track.h - bar_h) * at)
        Draw.roundedRect(bb, track.x, bar_y, track.w, bar_h, Theme.BLACK, math.floor(track.w / 2))
    end
    -- The colours, the chosen one ringed
    for _index, c in ipairs(self.cells or {}) do
        Draw.swatch(bb, self:abs(c.rel), self.paint_color(c.name), c.name == self.color)
    end
    if self.more_rel then
        Draw.icon(bb, self.pressed == "more" and "more_inv" or "more", self:abs(self.more_rel))
    end
    -- The buttons, under a line and split by one
    local left_button = self:abs(self.left_rel)
    Draw.fill(bb, frame.x + border, left_button.y, frame.w - 2 * border, 1, Theme.BLACK)
    self:paintButton(
        bb,
        self.left_rel,
        (self.editing or self.viewing) and _("Delete") or _("Cancel"),
        true,
        self.pressed == "left"
    )
    if self.viewing then
        self:paintButton(bb, self.right_rel, _("Edit"), true, self.pressed == "right")
    else
        self:paintButton(bb, self.right_rel, _("Save"), self:canSave(), self.pressed == "right")
    end
    local rr = self:abs(self.right_rel)
    Draw.fill(bb, rr.x, rr.y, 1, rr.h, Theme.BLACK)
end

function CommentDialog:show()
    UIManager:show(self)
    if self.viewing then
        -- Where it would be above the keyboard (its size is known before it's shown)
        self:place()
        UIManager:setDirty(self, "ui")
        return
    end
    self.input:onShowKeyboard()
    -- The keyboard is up: placed above it
    self:place()
    UIManager:setDirty(self, "ui")
end

function CommentDialog:close()
    if self.closed then return end
    self.closed = true
    self:cancelClipboard()
    self.input:onCloseKeyboard()
    UIManager:close(self, "ui")
    -- The page under the fade
    UIManager:setDirty(nil, "ui")
end

function CommentDialog:onClose()
    self:close()
    if self.on_cancel then self.on_cancel() end
    return true
end

-- Anywhere else, beside it too, does nothing (its MouseArea fills the screen)
function CommentDialog:onTapElse()
    return true
end

-- ···: KOReader's extras, as the firmware's popup menu
function CommentDialog:showMore()
    local input = self.input
    local items = {}
    local function add(text, action)
        table.insert(items, { text = text, callback = action })
    end
    if self.highlighted_text and self.highlighted_text ~= "" then
        add(_("Paste highlighted text"), function()
            input:addChars(self.highlighted_text)
        end)
    end
    if Device:hasClipboard() then
        add(_("Paste"), function()
            local text = Device.input.getClipboardText()
            if text and text ~= "" then input:addChars(text) end
        end)
        add(_("Copy all"), function()
            Device.input.setClipboardText(input:getText() or "")
            PbMessage.info {
                text = _("All text copied to clipboard."),
                icon = "done",
                skippable = true,
            }
        end)
    end
    add(_("Delete all"), function()
        input:delAll()
    end)
    add(_("Undo last deletion"), function()
        input:undoLastDeletion()
    end)
    Choice:new({
        -- Above KOReader's keyboard, itself modal, which would otherwise take its taps
        modal = true,
        choices = items,
        plain = true,
        area = Geom:new { x = 0, y = 0, w = self.dimen.w, h = self.dimen.h },
        center = self.frame,
    }):show()
end

-- KOReader's text box opens its clipboard menu as soon as a press becomes a hold, which a
-- press to scroll can, waiting a moment too long. Here it waits CLIPBOARD_DELAY more, and
-- doesn't open if the finger moves (then it scrolls: onHoldPan) or lifts first
local CLIPBOARD_DELAY = 0.6

function CommentDialog:delayClipboard()
    local input = self.input
    Patch.wrap(input, "onHoldTextBox", function(original, input_text, arg, ges)
        self:cancelClipboard()
        self.clipboard_later = function()
            self.clipboard_later = nil
            original(input_text, arg, ges)
        end
        UIManager:scheduleIn(CLIPBOARD_DELAY, self.clipboard_later)
        return true
    end)
    Patch.wrap(input, "onHoldReleaseTextBox", function(original, it, arg, ges)
        if self:cancelClipboard() then return true end
        return original(it, arg, ges)
    end)
end

-- Returns true if the menu was still to open
function CommentDialog:cancelClipboard()
    if not self.clipboard_later then return false end
    UIManager:unschedule(self.clipboard_later)
    self.clipboard_later = nil
    return true
end

-- A finger held, then moved: a drag, not the clipboard menu
function CommentDialog:onHoldPan(arg, ges)
    self:cancelClipboard()
    return self:onPan(arg, ges)
end

function CommentDialog:onHoldRelease()
    self:cancelClipboard()
    self.panning = nil
    return true
end

-- A drag that starts in the box scrolls the text with the finger, a line at a time
function CommentDialog:onPan(_args, ges)
    local text_widget = self.input.text_widget
    if not (text_widget and text_widget.text_widget and text_widget.text_widget.scrollLines) then
        return true
    end
    if not self.panning then
        local box = self:abs(self.box_rel)
        local point = ges.start_pos or ges.pos
        if
            not (
                point.x >= box.x
                and point.x < box.x + box.w
                and point.y >= box.y
                and point.y < box.y + box.h
            )
        then
            return true
        end
        self.panning = { applied = 0 }
    end
    local line_h = text_widget:getLineHeight()
    local lines = math.floor(-(ges.relative and ges.relative.y or 0) / line_h + 0.5)
    local delta = lines - self.panning.applied
    if delta ~= 0 then
        text_widget.text_widget:scrollLines(delta)
        text_widget:updateScrollBar(true)
        self.panning.applied = lines
    end
    return true
end

function CommentDialog:onPanRelease()
    self.panning = nil
    return true
end

function CommentDialog:onSetDimensions()
    return self:onClose()
end

return CommentDialog
