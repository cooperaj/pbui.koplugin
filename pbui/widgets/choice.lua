--[[--
The firmware's popup for choosing a setting's value: a list with radio buttons beside the
setting's row, pointing at it, with everything but the row faded.

Given an area instead of a row, it's the firmware's popup menu instead (Book info's
CHOOSE ACTION): centred in the area, which alone is faded, with no pointer, at least
dp(280) wide; or centred on `center` (kept in the area). Choices with an icon show it where
the radio button would be; with `plain`, choices are text alone, from the left margin
(TreePopup's internalLeftMargin).

Given `beside`, a rect (a note's margin icon, noteicons.lua; the `note-icon-hold` capture),
it's the firmware's menu for a note: just right of the rect, pointing at it, centred on it
and kept on screen, everything but the rect faded.

A choice with a `sublist` opens it in its place, under the choice's text as a title, as the
firmware's TreePopup does (placingMethod Substitute, DictionaryMorePopup.qml): the title
in BodySBold, pixelsFromDesign(95) high with its text 20 from the bottom. A choice's own
`callback` is called instead of on_choose. A choice with a sublist shows the firmware's arrow
(desktop_arrow_right) at its row's end, dp(12) after the text (ListPopup.qml's arrowImage,
with DictionaryMorePopup's internalSpacing), pixelsFromDesign(28) in from the edge.

With `compact`, it's note mode's menu for a mark instead (NotesModeMenu.qml, its
BitmapTextButtons; the `notemode-mark-menu-stock` capture): centred on the screen, nothing
faded, as narrow as its items: each row dp(57) high, the icon at its own size with the
text straight after it, dp(13) either side of the widest, dp(7) inside the frame; no space
above or below; a dp(1) line between rows, reaching dp(7) past the rows' text on either
side.

Measured from the firmware's Settings (Complete Page Refresh): a border of the firmware's
dialogs (defaultDialogBorderThickness, dp(4.32), with defaultDialogBorderRadius), dp(6.9)
inside it above and below, rows dp(51) high split by thin lines, the radio's centre
dp(44.6) and the text dp(71.3) from the left edge, and what's beneath faded from black to grey 176.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Fade = require("pbui/base/fade")
local Icons = require("pbui/base/icons")
local Overlay = require("pbui/base/overlay")
local Theme = require("pbui/base/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local Choice = Overlay:extend {
    name = "pbui_choice",
    -- The choices: { text = ..., checked = bool } or { text = ..., icon = name }; with
    -- `callback`, called when it's chosen (else on_choose)
    choices = nil,
    -- The row it's for, kept unfaded, which it points at
    row = nil,
    -- Or, for a menu: the area it's centred in, the only part faded
    area = nil,
    -- And, optionally, a rect to centre it on instead
    center = nil,
    -- Or a rect to show it beside, pointing at it
    beside = nil,
    -- Text alone, no radio buttons or icons
    plain = false,
    -- With plain: as wide as its text needs, the firmware's text-only row menu (the
    -- `bookmarks-tab-hold` capture: the text dp(29) in, dp(57) after the longest; from the
    -- screen's middle)
    fit = false,
    -- Note mode's mark menu (NotesModeMenu.qml): fitted, centred on the screen, unfaded
    compact = false,
    -- A title above the choices (a sublist's)
    title = nil,
    -- Called with a choice's index
    on_choose = nil,
    -- Called when it's closed without a choice
    on_cancel = nil,
}

local BORDER = 4.32 -- defaultDialogBorderThickness, in dp
local ITEM_H = 51 -- ttsPopupMenuItemHeight, in dp
local FADE = 176 / 255 -- black beneath shows as grey 176

--- How many choices fit on the screen, for deciding between this and a page.
function Choice.fits(count)
    local border = dp(BORDER)
    local avail = Screen:getHeight() - 2 * dp(2.3) - 2 * border - 2 * dp(6.9)
    return count <= math.floor(avail / dp(ITEM_H))
end

function Choice:init()
    -- A sublist may be handed its popup's fade (FilterPopup)
    self.fader = self.fader or Fade.new(FADE)
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }
    -- Not pointing at a row: centred over the whole screen, all of it faded
    if not self.row and not self.area and not self.beside then self.area = self.dimen:copy() end
    self:keys { Cancel = "Back" }
    self:layout(w, h)
    self:layoutTargets()
    self:listen { "tap" }
end

-- Each choice, its row pressed (laid out again by a popup that places its rows itself)
function Choice:layoutTargets()
    self.targets = {}
    for i = 1, #self.choices do
        local row_rect = self:itemRect(i)
        self.targets[i] = {
            id = i,
            rect = row_rect,
            hit = Overlay.halfOpen(row_rect),
            action = function()
                self:choose(i)
            end,
        }
    end
end

-- The popup's size and place
function Choice:layout(w, h)
    local border = dp(BORDER)
    local pad = dp(6.9)
    self.border, self.pad, self.item_h = border, pad, dp(ITEM_H)
    self.radio_x, self.text_x = dp(44.6), dp(71.3) -- the radio's centre, the text, from the left
    if self.plain then self.text_x = self.fit and dp(29) or border + fd(28) end
    if self.compact then return self:layoutCompact(w, h) end
    local face = Theme.face("body")
    local text_w = 0
    self.arrow_w = Icons.size("desktop_arrow_right", dp(25)).w
    for _i, choice in ipairs(self.choices) do
        text_w = math.max(
            text_w,
            Draw.textWidth(choice.text, face)
                + (choice.sublist and dp(12) + self.arrow_w + fd(28) - dp(27) or 0)
        )
    end
    local right_pad = dp(27)
    local min_w = self.area and dp(280) or dp(235)
    if self.fit then
        right_pad, min_w = dp(57) - border, 0
    end
    local popup_w = math.min(w - dp(30), math.max(min_w, self.text_x + text_w + right_pad + border))
    -- The text_w check below may widen it for a title
    self.title_h = self.title and fd(95) or 0
    if self.title then
        text_w = math.max(
            text_w,
            Draw.textWidth(self.title, Theme.face("body_small", true))
                - self.text_x
                + border
                + dp(10)
        )
        popup_w = math.min(w - dp(30), math.max(min_w, self.text_x + text_w + right_pad + border))
    end
    local popup_h = 2 * border + 2 * pad + self.title_h + #self.choices * self.item_h
    if self.area then
        local area = self.area
        local center_rect = self.center or area
        local popup_x = center_rect.x + math.floor((center_rect.w - popup_w) / 2)
        local popup_y = center_rect.y + math.floor((center_rect.h - popup_h) / 2)
        popup_x = math.max(area.x + dp(8), math.min(area.x + area.w - dp(8) - popup_w, popup_x))
        popup_y = math.max(area.y + dp(8), math.min(area.y + area.h - dp(8) - popup_h, popup_y))
        self.popup = Geom:new { x = popup_x, y = popup_y, w = popup_w, h = popup_h }
        return
    end
    local margin = dp(2.3)
    if self.beside then
        -- Its pointer's tip at the rect's right edge
        local beside = self.beside
        local popup_x = math.min(w - margin - popup_w, beside.x + beside.w + dp(7.4))
        local center = beside.y + math.floor(beside.h / 2)
        local popup_y =
            math.max(margin, math.min(h - margin - popup_h, center - math.floor(popup_h / 2)))
        self.popup = Geom:new { x = popup_x, y = popup_y, w = popup_w, h = popup_h }
        self.pointer_y = math.max(popup_y + dp(16), math.min(popup_y + popup_h - dp(16), center))
        return
    end
    -- Beside the row at the screen's right, centred on it, kept on screen; a fitted one
    -- from the screen's middle (the `bookmarks-tab-hold` capture)
    local popup_x = w - dp(5) - popup_w
    if self.fit then popup_x = math.min(popup_x, math.floor(w / 2)) end
    local center = self.row.y + math.floor(self.row.h / 2)
    local popup_y =
        math.max(margin, math.min(h - margin - popup_h, center - math.floor(popup_h / 2)))
    self.popup = Geom:new { x = popup_x, y = popup_y, w = popup_w, h = popup_h }
    self.pointer_y = math.max(popup_y + dp(16), math.min(popup_y + popup_h - dp(16), center))
end

-- Note mode's mark menu's size and place (see the header)
function Choice:layoutCompact(w, h)
    local face = Theme.face("body")
    local border, offset, side = self.border, dp(7), dp(13)
    self.item_h, self.pad, self.title_h, self.gap = dp(57), 0, 0, dp(1)
    local content = 0
    for _i, choice in ipairs(self.choices) do
        content = math.max(content, Icons.size(choice.icon).w + Draw.textWidth(choice.text, face))
    end
    local col_w = content + 2 * side
    local popup_w = col_w + 2 * border + 2 * offset
    local choice_count = #self.choices
    local popup_h = 2 * border + choice_count * self.item_h + (choice_count - 1) * self.gap
    self.popup = Geom:new {
        x = math.floor((w - popup_w) / 2),
        y = math.floor((h - popup_h) / 2),
        w = popup_w,
        h = popup_h,
    }
    -- The rows' column, and the lines between them
    self.column = { x = self.popup.x + border + offset, w = col_w }
    self.line = { x = self.column.x + side - offset, w = col_w - 2 * side + 2 * offset }
    self.area = nil
end

function Choice:itemRect(i)
    local popup = self.popup
    if self.compact then
        return Geom:new {
            x = self.column.x,
            y = popup.y + self.border + (i - 1) * (self.item_h + self.gap),
            w = self.column.w,
            h = self.item_h,
        }
    end
    return Geom:new {
        x = popup.x + self.border,
        y = popup.y + self.border + self.pad + self.title_h + (i - 1) * self.item_h,
        w = popup.w - 2 * self.border,
        h = self.item_h,
    }
end

-- Fades everything but the row, once, and keeps it (see Panel:paintFade)
-- The given area faded, or everything but the row it's for
function Choice:paintFade(bb)
    if self.compact then return end
    if self.beside then
        self.fader:paint(bb, self.dimen, self.beside)
    elseif self.area then
        self.fader:paint(bb, self.area, nil, self.dimen)
    else
        local row_rect = self.row
        self.fader:paint(
            bb,
            self.dimen,
            Geom:new { x = 0, y = row_rect.y, w = self.dimen.w, h = row_rect.h }
        )
    end
end

function Choice:paintTo(bb, x, y)
    if self.compact then return self:paintCompact(bb) end
    self:paintFade(bb)
    local popup = self.popup
    local border = self.border
    Draw.dialogFrame(bb, popup, border)
    -- The pointer: a notch out of the left edge at the row
    if self.pointer_y then
        local tip = dp(7.4)
        local half = dp(7.4)
        for i = 0, tip do
            local span = math.floor(half * (tip - i) / tip)
            Draw.fill(bb, popup.x - i, self.pointer_y - span, 1, 2 * span + 1, Theme.BLACK)
        end
    end
    local face = Theme.face("body")
    local radio = Theme.icon_size
    if self.title then
        local title_face = Theme.face("body_small", true)
        local text_x = popup.x + border + dp(10)
        local line_h = math.floor(title_face.size * 1.4)
        Draw.text(
            bb,
            self.title,
            title_face,
            Geom:new {
                x = text_x,
                y = popup.y + border + self.pad + self.title_h - fd(20) - line_h,
                w = popup.x + popup.w - border - dp(10) - text_x,
                h = line_h,
            },
            "left"
        )
    end
    for i, choice in ipairs(self.choices) do
        local row_rect = self:itemRect(i)
        if not self.plain then
            Draw.icon(
                bb,
                choice.icon or (choice.checked and "radiobtn_checked" or "radiobtn"),
                Geom:new {
                    x = popup.x + self.radio_x - math.floor(radio / 2),
                    y = row_rect.y,
                    w = radio,
                    h = row_rect.h,
                }
            )
        end
        local text_r = popup.x + popup.w - border - dp(10)
        if choice.sublist then
            local arrow_x = popup.x + popup.w - border - fd(28) - self.arrow_w
            Draw.icon(
                bb,
                "desktop_arrow_right",
                Geom:new { x = arrow_x, y = row_rect.y, w = self.arrow_w, h = row_rect.h }
            )
            text_r = arrow_x - dp(12)
        end
        Draw.text(
            bb,
            choice.text,
            face,
            Geom:new {
                x = popup.x + self.text_x,
                y = row_rect.y,
                w = text_r - (popup.x + self.text_x),
                h = row_rect.h,
            },
            "left"
        )
        if i < #self.choices then
            Draw.fill(
                bb,
                row_rect.x + dp(15),
                row_rect.y + row_rect.h - 1,
                row_rect.w - 2 * dp(15),
                1,
                Theme.BLACK
            )
        end
        -- Only while pressed, redrawn a moment later (draw.lua, "Two device pitfalls", 2)
        if self.pressed == i then
            bb:invertRect(row_rect.x, row_rect.y, row_rect.w, row_rect.h - 1)
        end
    end
end

-- Note mode's mark menu: each icon at its size, its text after it, lines between rows; a
-- pressed row inverted
function Choice:paintCompact(bb)
    Draw.dialogFrame(bb, self.popup, self.border)
    local face = Theme.face("body")
    for i, choice in ipairs(self.choices) do
        local row_rect = self:itemRect(i)
        local size = Icons.size(choice.icon)
        Draw.icon(
            bb,
            choice.icon,
            Geom:new { x = row_rect.x, y = row_rect.y, w = size.w, h = row_rect.h }
        )
        Draw.text(
            bb,
            choice.text,
            face,
            Geom:new {
                x = row_rect.x + size.w,
                y = row_rect.y,
                w = row_rect.w - size.w,
                h = row_rect.h,
            },
            "left"
        )
        if i < #self.choices then
            Draw.fill(bb, self.line.x, row_rect.y + row_rect.h, self.line.w, self.gap, Theme.BLACK)
        end
        if self.pressed == i then bb:invertRect(row_rect.x, row_rect.y, row_rect.w, row_rect.h) end
    end
end

function Choice:show()
    -- The page beneath only dimmed (or, compact, untouched): opened plain, its swatches HQ
    self:showOver()
end

function Choice:onClose()
    UIManager:close(self)
    UIManager:setDirty(nil, "ui", self.dimen)
    if self.fader then self.fader:free() end
    return true
end

-- Anywhere else closes it unchanged
function Choice:onTapElse()
    return self:onCancel()
end

--- The i-th choice taken, as a tap on it takes it once it has shown pressed: its sublist
--- opened, or the popup closed and its callback (or on_choose) called
function Choice:choose(i)
    local choice = self.choices[i]
    if choice.sublist then
        -- Shown before this closes, so a popup covering the screen keeps what's beneath
        -- from being drawn again in between
        self:openSublist(choice)
        self:onClose()
        return
    end
    self:onClose()
    if choice.callback then
        choice.callback()
    elseif self.on_choose then
        self.on_choose(i)
    end
end

-- A choice's sublist, in the popup's place
function Choice:openSublist(choice)
    Choice:new({
        choices = choice.sublist,
        title = choice.text,
        plain = choice.plain_sublist,
        row = self.row,
        area = self.area,
        center = self.popup,
        on_choose = self.on_choose,
        on_cancel = self.on_cancel,
    }):show()
end

function Choice:onCancel()
    self:onClose()
    if self.on_cancel then self.on_cancel() end
    return true
end

return Choice
