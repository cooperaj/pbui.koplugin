--[[--
The firmware's TreePopup with counts (the notes' filter, NotesFilterPopup.qml; the
`contents-notes-filter` capture), under the header button that opens it, its right edge
on the button's: everything faded but the popup and the button.

- A border of the firmware's dialogs (dp(4.32), rounded). An optional header,
  pixelsFromDesign(95) high, its text centred in capitals 20 from its bottom, then a line.
- Rows defaultListItemHeight (dp(54) and a line) high, split by thin lines, inset
  pixelsFromDesign(28): a radio button, the choice's icon (or colour swatches), its text,
  and its count "(n)" at the right; a choice with a sublist has the arrow after its count
  and opens it in its place.

Choices: { text, checked, icon = name or swatches = { colour, ... }, count, sublist,
callback }.

With `plain`, it's the firmware's real popup menu instead (the notes' sort,
NotesSortButton.qml's openRealPopupMenu; the `stock-notes-sort` capture): text alone,
dp(25.3) in from the border, rows dp(52) high between dp(6.9) above and below, split by
dotted lines; the chosen row a black block with rounded corners, dp(10.66) in from the
border, its text white, and no line beside it. As wide as its text and its margins.
]]

local Geom = require("ui/geometry")
local Screen = require("device").screen

local Choice = require("pbui/choice")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Theme = require("pbui/theme")

local dp, fd = Theme.dp, Theme.fromDesign

local FilterPopup = Choice:extend{
    name = "pbui_filter_popup",
    -- The header button it opens under, kept unfaded
    below = nil,
    -- A header above the choices, in capitals
    header = nil,
}

local FADE = 176 / 255

local function iconW(name)
    local w = Icons.widget(name)
    return w and w:getSize().w or Theme.icon_size
end

function FilterPopup:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.area = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    Choice.init(self) -- gestures and keys; its layout is replaced below
    local border = self.border
    self.item_h = self.plain and dp(52) or dp(54) + 1
    self.inset = self.plain and dp(25.3) or fd(28)
    self.header_h = self.header and fd(95) or 0
    self.title_h = self.header_h
    self.pad = self.plain and dp(6.9) or 0
    local face = Theme.face("body")
    self.face = face
    local radio_w = iconW("radiobtn")
    local icon_w = Theme.icon_size
    self.arrow_w = iconW("desktop_arrow_right")
    self.radio_x = border + self.inset
    if self.plain then
        self.text_x = border + self.inset
    else
        self.icon_x = self.radio_x + radio_w + 1
        self.text_x = self.icon_x
        -- An icon's column only when a choice has one (the sort's don't)
        for _, c in ipairs(self.choices) do
            if c.icon or c.swatches then
                self.text_x = self.icon_x + icon_w + 1
                break
            end
        end
    end
    self.icon_w, self.radio_w = icon_w, radio_w
    local content = 0
    for _, c in ipairs(self.choices) do
        local w = Draw.textWidth(c.text, face)
        if c.count then w = w + dp(12) + Draw.textWidth("(" .. c.count .. ")", face) end
        if c.sublist then w = w + dp(12) + self.arrow_w end
        content = math.max(content, w)
    end
    local pw = self.text_x + content + self.inset + border
    if self.header then
        pw = math.max(pw, Draw.textWidth(self.header:upper(), face) + 2 * (border + self.inset))
    end
    if not self.plain then pw = math.min(sw - dp(16), math.max(dp(235), pw)) end
    if self.plain then pw = math.min(sw - dp(16), self.text_x + content + self.inset + border) end
    local ph = 2 * border + 2 * self.pad + self.header_h + #self.choices * self.item_h
    -- Under the button, right edges together, kept on the screen
    local b = self.below
    local px = b and (b.x + b.w - pw) or math.floor((sw - pw) / 2)
    px = math.max(dp(8), math.min(sw - dp(8) - pw, px))
    local py = b and (b.y + b.h - dp(2)) or math.floor((sh - ph) / 2)
    py = math.max(dp(8), math.min(sh - dp(8) - ph, py))
    self.popup = Geom:new{ x = px, y = py, w = pw, h = ph }
    self.row = nil
    self.area = Geom:new{ x = 0, y = 0, w = sw, h = sh }
end

function FilterPopup:itemRect(i)
    local p = self.popup
    return Geom:new{
        x = p.x + self.border, y = p.y + self.border + self.pad + self.header_h + (i - 1) * self.item_h,
        w = p.w - 2 * self.border, h = self.item_h,
    }
end

-- Everything faded but the button it opened from
function FilterPopup:paintFade(bb)
    if self.fade then
        Draw.blitFrom(bb, self.fade, 0, 0, 0, 0, self.dimen.w, self.dimen.h)
        return
    end
    local keep
    local b = self.below
    if b then
        keep = Draw.buffer(b.w, b.h, bb)
        Draw.blitFrom(keep, bb, 0, 0, b.x, b.y, b.w, b.h)
    end
    Draw.lighten(bb, 0, 0, self.dimen.w, self.dimen.h, FADE)
    if keep then
        Draw.blitFrom(bb, keep, b.x, b.y, 0, 0, b.w, b.h)
        keep:free()
    end
    self.fade = Draw.buffer(self.dimen.w, self.dimen.h, bb)
    Draw.blitFrom(self.fade, bb, 0, 0, 0, 0, self.dimen.w, self.dimen.h)
end

local function paintSwatches(bb, colors, rect)
    local cx, cy = rect.x + math.floor(rect.w / 2), rect.y + math.floor(rect.h / 2)
    if #colors == 1 then
        bb:paintCircle(cx, cy, dp(18.13), colors[1])
        return
    end
    -- Four small ones, a square of them
    local r = dp(9)
    local off = dp(10)
    local spots = { { -off, -off }, { off, -off }, { -off, off }, { off, off } }
    for i, c in ipairs(colors) do
        local s = spots[i]
        if s then bb:paintCircle(cx + s[1], cy + s[2], r, c) end
    end
end

function FilterPopup:paintTo(bb)
    self:paintFade(bb)
    local p = self.popup
    local border = self.border
    local radius = math.floor(dp(5.3) + border / 2)
    bb:paintRoundedRect(p.x, p.y, p.w, p.h, Theme.BLACK, radius)
    bb:paintRoundedRect(p.x + border, p.y + border, p.w - 2 * border, p.h - 2 * border, Theme.WHITE, math.max(0, radius - border))
    local face = self.face
    local inner_l, inner_r = p.x + border + self.inset, p.x + p.w - border - self.inset
    if self.header then
        local th = math.floor(face.size * 1.4)
        Draw.text(bb, self.header:upper(), face, Geom:new{ x = p.x, y = p.y + border + self.header_h - fd(20) - th, w = p.w, h = th })
        Draw.fill(bb, inner_l, p.y + border + self.header_h - 1, inner_r - inner_l, 1, Theme.BLACK)
    end
    if self.plain then return self:paintMenu(bb) end
    for i, c in ipairs(self.choices) do
        local r = self:itemRect(i)
        if not self.plain then
            Draw.icon(bb, c.checked and "radiobtn_checked" or "radiobtn",
                Geom:new{ x = p.x + self.radio_x, y = r.y, w = self.radio_w, h = r.h })
            local ir = Geom:new{ x = p.x + self.icon_x, y = r.y, w = self.icon_w, h = r.h }
            if c.swatches then
                paintSwatches(bb, c.swatches, ir)
            elseif c.icon then
                Draw.icon(bb, c.icon, ir)
            end
            if c.badge then
                -- A small colour spot at the icon's top left (the firmware's small_circle)
                bb:paintCircle(ir.x + dp(14), r.y + math.floor((r.h - self.icon_w) / 2) + dp(14), dp(7), c.badge)
            end
        end
        local right = inner_r
        if c.sublist then
            Draw.icon(bb, "desktop_arrow_right", Geom:new{ x = right - self.arrow_w, y = r.y, w = self.arrow_w, h = r.h })
            right = right - self.arrow_w - dp(12)
        end
        if c.count then
            local count = "(" .. c.count .. ")"
            local cw = Draw.textWidth(count, face)
            Draw.text(bb, count, face, Geom:new{ x = right - cw, y = r.y, w = cw, h = r.h })
            right = right - cw - dp(12)
        end
        Draw.text(bb, c.text, face, Geom:new{ x = p.x + self.text_x, y = r.y, w = right - (p.x + self.text_x), h = r.h }, "left")
        if i < #self.choices then
            Draw.fill(bb, inner_l, r.y + r.h - 1, inner_r - inner_l, 1, Theme.BLACK)
        end
        -- Only while pressed, redrawn a moment later (draw.lua, "Two device pitfalls", 2)
        if self.pressed == i then bb:invertRect(r.x, r.y, r.w, r.h - 1) end
    end
end

-- The real popup menu's rows (plain): the chosen one a black block, dotted lines between
-- the others
function FilterPopup:paintMenu(bb)
    local p = self.popup
    local border = self.border
    local block_l, block_r = p.x + border + dp(10.66), p.x + p.w - border - dp(10.66)
    for i, c in ipairs(self.choices) do
        local r = self:itemRect(i)
        local chosen = c.checked or self.pressed == i
        if chosen then
            bb:paintRoundedRect(block_l, r.y, block_r - block_l, r.h, Theme.BLACK, dp(4))
        end
        Draw.text(bb, c.text, self.face, Geom:new{ x = p.x + self.text_x, y = r.y, w = p.w - 2 * self.text_x, h = r.h },
            "left", chosen and Theme.WHITE or Theme.BLACK)
        local next_chosen = self.choices[i + 1] and (self.choices[i + 1].checked or self.pressed == i + 1)
        if i < #self.choices and not chosen and not next_chosen then
            Draw.dottedLine(bb, block_l + dp(5), r.y + r.h - 1, block_r - block_l - dp(10), Theme.BLACK)
        end
    end
end

-- A sublist in the popup's place, under the same button
function FilterPopup:openSublist(c)
    FilterPopup:new{
        choices = c.sublist,
        below = self.below,
        on_choose = self.on_choose,
        on_cancel = self.on_cancel,
    }:show()
end

return FilterPopup
