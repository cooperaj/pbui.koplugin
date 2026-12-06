--[[--
The firmware's TreePopup with counts (the notes' filter, NotesFilterPopup.qml; the
`contents-notes-filter` capture), under the header button that opens it, its right edge
on the button's: everything faded but the popup and the button.

- The shared controls' popup border (dialogBorderWidth, pixelsFromDesign(8), with
  defaultDialogBorderRadius). An optional header,
  pixelsFromDesign(95) high, its text centred in capitals 20 from its bottom, then a line.
- Rows defaultListItemHeight (dp(54) and a line) high, split by thin lines, inset
  pixelsFromDesign(28): a radio button, the choice's icon (or colour swatches), its text,
  and its count "(n)" at the right; a choice with a sublist has the arrow after its count
  and opens it in its place.

Choices: { text, checked, icon = name or swatches = { colour, ... }, count, sublist,
callback }.

With `plain`, it's the firmware's real popup menu instead (the notes' sort,
NotesSortButton.qml's openRealPopupMenu, PopupMenu.qml as TextButton, MenuItemTextButton.qml;
the `stock-notes-sort` capture): text alone, rows listElementCompactHeight (dp(52)) high
between defaultMenuMargin (dp(6.5)) above and below, split by dotted lines; each row
listElementHoverFrameSideMargin in from the border, the chosen one a black block with
defaultElementBorderRadius (dp(5.4)) corners and white text, the text
listElementTextSideMargin into the row. As wide as PopupMenu's place() makes it.
]]

local Geom = require("ui/geometry")
local Screen = require("device").screen

local Choice = require("pbui/widgets/choice")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Theme = require("pbui/base/theme")

local dp, fd = Theme.dp, Theme.fromDesign

local FilterPopup = Choice:extend {
    name = "pbui_filter_popup",
    -- The header button it opens under, kept unfaded
    below = nil,
    -- A header above the choices, in capitals
    header = nil,
}

function FilterPopup:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    Choice.init(self) -- gestures and keys; its layout is replaced below
    -- It paints the whole screen (the rest faded), so what's beneath isn't drawn again under
    -- it: a tab asking for dithered refreshes (the notes' colours) gets one when the last
    -- popup closes, not one each time a popup opens or gives way to its sublist
    self.covers_fullscreen = true
    -- The shared controls' popup (ListPopup.qml, PopupMenu.qml): dialogBorderWidth
    self.border = fd(8)
    local border = self.border
    self.item_h = self.plain and dp(52) or dp(54) + 1
    -- PopupMenu's listElementHoverFrameSideMargin: the scroll indicator's thickness, side
    -- margin and padding; the text is listElementTextSideMargin further in
    self.side = dp(4.3) + dp(4.3) + dp(2.2)
    self.inset = self.plain and self.side + dp(5.4) + dp(8.6) or fd(28)
    self.header_h = self.header and fd(95) or 0
    self.title_h = self.header_h
    self.pad = self.plain and dp(6.5) or 0
    local face = Theme.face("body")
    self.face = face
    local radio_w = Icons.size("radiobtn").w
    local icon_w = Theme.icon_size
    self.arrow_w = Icons.size("desktop_arrow_right").w
    self.radio_x = border + self.inset
    if self.plain then
        self.text_x = border + self.inset
    else
        self.icon_x = self.radio_x + radio_w + 1
        self.text_x = self.icon_x
        -- An icon's column only when a choice has one (the sort's don't)
        for _index, c in ipairs(self.choices) do
            if c.icon or c.swatches then
                self.text_x = self.icon_x + icon_w + 1
                break
            end
        end
    end
    self.icon_w, self.radio_w = icon_w, radio_w
    local content = 0
    for _index, c in ipairs(self.choices) do
        local w = Draw.textWidth(c.text, face)
        if c.count then w = w + dp(12) + Draw.textWidth("(" .. c.count .. ")", face) end
        if c.sublist then w = w + dp(12) + self.arrow_w end
        content = math.max(content, w)
    end
    local popup_w = self.text_x + content + self.inset + border
    if self.header then
        popup_w =
            math.max(popup_w, Draw.textWidth(self.header:upper(), face) + 2 * (border + self.inset))
    end
    if self.plain then
        -- PopupMenu's place(): four side margins and two corner radii besides the text
        popup_w = math.min(screen_w - dp(16), 2 * border + 4 * self.side + 2 * dp(5.4) + content)
    else
        popup_w = math.min(screen_w - dp(16), math.max(dp(235), popup_w))
    end
    local popup_h = 2 * border + 2 * self.pad + self.header_h + #self.choices * self.item_h
    -- Under the button, right edges together, kept on the screen
    local below = self.below
    local popup_x = below and (below.x + below.w - popup_w) or math.floor((screen_w - popup_w) / 2)
    popup_x = math.max(dp(8), math.min(screen_w - dp(8) - popup_w, popup_x))
    local popup_y = below and (below.y + below.h - dp(2)) or math.floor((screen_h - popup_h) / 2)
    popup_y = math.max(dp(8), math.min(screen_h - dp(8) - popup_h, popup_y))
    self.popup = Geom:new { x = popup_x, y = popup_y, w = popup_w, h = popup_h }
    self.row = nil
    self:layoutTargets()
end

-- Everything faded but the button it opened from
function FilterPopup:paintFade(bb)
    self.fader:paint(bb, self.dimen, self.below)
end

local function paintSwatches(bb, colors, rect)
    if #colors == 1 then
        Draw.swatch(bb, rect, colors[1])
        return
    end
    local center_x, center_y = rect.x + math.floor(rect.w / 2), rect.y + math.floor(rect.h / 2)
    -- Four small ones, a square of them
    local radius = dp(9)
    local off = dp(10)
    local spots = { { -off, -off }, { off, -off }, { -off, off }, { off, off } }
    for i, c in ipairs(colors) do
        local s = spots[i]
        if s then Draw.circle(bb, center_x + s[1], center_y + s[2], radius, c) end
    end
end

function FilterPopup:paintTo(bb)
    self:paintFade(bb)
    local popup = self.popup
    local border = self.border
    Draw.dialogFrame(bb, popup, border, fd(14))
    local face = self.face
    local inner_l, inner_r = popup.x + border + self.inset, popup.x + popup.w - border - self.inset
    if self.header then
        local line_h = math.floor(face.size * 1.4)
        Draw.text(
            bb,
            self.header:upper(),
            face,
            Geom:new {
                x = popup.x,
                y = popup.y + border + self.header_h - fd(20) - line_h,
                w = popup.w,
                h = line_h,
            }
        )
        Draw.fill(
            bb,
            inner_l,
            popup.y + border + self.header_h - 1,
            inner_r - inner_l,
            1,
            Theme.BLACK
        )
    end
    if self.plain then return self:paintMenu(bb) end
    for i, choice in ipairs(self.choices) do
        local row_rect = self:itemRect(i)
        if not self.plain then
            Draw.icon(
                bb,
                choice.checked and "radiobtn_checked" or "radiobtn",
                Geom:new {
                    x = popup.x + self.radio_x,
                    y = row_rect.y,
                    w = self.radio_w,
                    h = row_rect.h,
                }
            )
            local icon_rect = Geom:new {
                x = popup.x + self.icon_x,
                y = row_rect.y,
                w = self.icon_w,
                h = row_rect.h,
            }
            if choice.swatches then
                paintSwatches(bb, choice.swatches, icon_rect)
            elseif choice.icon then
                Draw.icon(bb, choice.icon, icon_rect)
            end
            if choice.badge then
                -- A small colour spot at the icon's top left (the firmware's small_circle)
                Draw.circle(
                    bb,
                    icon_rect.x + dp(14),
                    row_rect.y + math.floor((row_rect.h - self.icon_w) / 2) + dp(14),
                    dp(7),
                    choice.badge
                )
            end
        end
        local right = inner_r
        if choice.sublist then
            Draw.icon(
                bb,
                "desktop_arrow_right",
                Geom:new {
                    x = right - self.arrow_w,
                    y = row_rect.y,
                    w = self.arrow_w,
                    h = row_rect.h,
                }
            )
            right = right - self.arrow_w - dp(12)
        end
        if choice.count then
            local count = "(" .. choice.count .. ")"
            local count_w = Draw.textWidth(count, face)
            Draw.text(
                bb,
                count,
                face,
                Geom:new { x = right - count_w, y = row_rect.y, w = count_w, h = row_rect.h }
            )
            right = right - count_w - dp(12)
        end
        Draw.text(
            bb,
            choice.text,
            face,
            Geom:new {
                x = popup.x + self.text_x,
                y = row_rect.y,
                w = right - (popup.x + self.text_x),
                h = row_rect.h,
            },
            "left"
        )
        if i < #self.choices then
            Draw.fill(bb, inner_l, row_rect.y + row_rect.h - 1, inner_r - inner_l, 1, Theme.BLACK)
        end
        -- Only while pressed, redrawn a moment later (draw.lua, "Two device pitfalls", 2)
        if self.pressed == i then
            bb:invertRect(row_rect.x, row_rect.y, row_rect.w, row_rect.h - 1)
        end
    end
end

-- The real popup menu's rows (plain): the chosen one a black block, dotted lines between
-- the others
function FilterPopup:paintMenu(bb)
    local popup = self.popup
    local border = self.border
    local block_l, block_r = popup.x + border + self.side, popup.x + popup.w - border - self.side
    for i, choice in ipairs(self.choices) do
        local row_rect = self:itemRect(i)
        local chosen = choice.checked or self.pressed == i
        if chosen then
            Draw.roundedRect(
                bb,
                block_l,
                row_rect.y,
                block_r - block_l,
                row_rect.h,
                Theme.BLACK,
                dp(5.4)
            )
        end
        Draw.text(
            bb,
            choice.text,
            self.face,
            Geom:new {
                x = popup.x + self.text_x,
                y = row_rect.y,
                w = popup.w - 2 * self.text_x,
                h = row_rect.h,
            },
            "left",
            chosen and Theme.WHITE or Theme.BLACK
        )
        local next_chosen = self.choices[i + 1]
            and (self.choices[i + 1].checked or self.pressed == i + 1)
        if i < #self.choices and not chosen and not next_chosen then
            Draw.dottedLine(
                bb,
                block_l + dp(5.4),
                row_rect.y + row_rect.h - 1,
                block_r - block_l - 2 * dp(5.4),
                Theme.BLACK
            )
        end
    end
end

-- A sublist in the popup's place, under the same button
function FilterPopup:openSublist(choice)
    -- Over the same faded screen: this one's fade handed on, the screen beneath not drawn again
    local fader = self.fader
    self.fader = nil
    FilterPopup:new({
        fader = fader,
        choices = choice.sublist,
        below = self.below,
        on_choose = self.on_choose,
        on_cancel = self.on_cancel,
    }):show()
end

return FilterPopup
