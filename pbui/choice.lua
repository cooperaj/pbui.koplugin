--[[--
The firmware's popup for choosing a setting's value: a list with radio buttons beside the
setting's row, pointing at it, with everything but the row faded.

Given an area instead of a row, it's the firmware's popup menu instead (Book info's
CHOOSE ACTION): centred in the area, which alone is faded, with no pointer, at least
dp(280) wide; or centred on `center` (kept in the area). Choices with an icon show it where
the radio button would be; with `plain`, choices are text alone, from the left margin
(TreePopup's internalLeftMargin).

Measured from the Era Color's Settings (Complete Page Refresh): a border of the firmware's
dialogs (defaultDialogBorderThickness, dp(4.32), with defaultDialogBorderRadius), 15 px
inside it above and below, rows dp(51) high split by thin lines, the radio's centre 97 px
and the text 155 px from the left edge, and what's beneath faded from black to grey 176.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/draw")
local Theme = require("pbui/theme")

local dp = Theme.dp

local Choice = InputContainer:extend{
    name = "pbui_choice",
    -- The choices: { text = ..., checked = bool } or { text = ..., icon = name }
    choices = nil,
    -- The row it's for, kept unfaded, which it points at
    row = nil,
    -- Or, for a menu: the area it's centred in, the only part faded
    area = nil,
    -- And, optionally, a rect to centre it on instead
    center = nil,
    -- Text alone, no radio buttons or icons
    plain = false,
    -- Called with a choice's index
    on_choose = nil,
    -- Called when it's closed without a choice
    on_cancel = nil,
}

local BORDER = 4.32           -- defaultDialogBorderThickness, in dp
local ITEM_H = 51             -- ttsPopupMenuItemHeight, in dp
local FADE = 176 / 255        -- black beneath shows as grey 176

--- How many choices fit on the screen, for deciding between this and a page.
function Choice.fits(count)
    local border = dp(BORDER)
    local avail = Screen:getHeight() - 2 * dp(2.3) - 2 * border - 2 * dp(6.9)
    return count <= math.floor(avail / dp(ITEM_H))
end

function Choice:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = w, h = h }
    self.covers_fullscreen = false
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
    }
    if Device:hasKeys() then
        self.key_events = { Cancel = { { Device.input.group.Back } } }
    end

    local border = dp(BORDER)
    local pad = dp(6.9)
    self.border, self.pad, self.item_h = border, pad, dp(ITEM_H)
    self.radio_x, self.text_x = dp(44.6), dp(71.3) -- the radio's centre, the text, from the left
    if self.plain then self.text_x = border + Theme.fromDesign(28) end
    local face = Theme.face("body")
    local text_w = 0
    for _i, c in ipairs(self.choices) do
        text_w = math.max(text_w, Draw.textWidth(c.text, face))
    end
    local right_pad = dp(27)
    local min_w = self.area and dp(280) or dp(235)
    local pw = math.min(w - dp(30), math.max(min_w, self.text_x + text_w + right_pad + border))
    local ph = 2 * border + 2 * pad + #self.choices * self.item_h
    if self.area then
        local a = self.area
        local c = self.center or a
        local px = c.x + math.floor((c.w - pw) / 2)
        local py = c.y + math.floor((c.h - ph) / 2)
        px = math.max(a.x + dp(8), math.min(a.x + a.w - dp(8) - pw, px))
        py = math.max(a.y + dp(8), math.min(a.y + a.h - dp(8) - ph, py))
        self.popup = Geom:new{ x = px, y = py, w = pw, h = ph }
        return
    end
    -- Beside the row at the screen's right, centred on it, kept on screen
    local margin = dp(2.3)
    local px = w - dp(5) - pw
    local center = self.row.y + math.floor(self.row.h / 2)
    local py = math.max(margin, math.min(h - margin - ph, center - math.floor(ph / 2)))
    self.popup = Geom:new{ x = px, y = py, w = pw, h = ph }
    self.pointer_y = math.max(py + dp(16), math.min(py + ph - dp(16), center))
end

function Choice:itemRect(i)
    local p = self.popup
    return Geom:new{
        x = p.x + self.border, y = p.y + self.border + self.pad + (i - 1) * self.item_h,
        w = p.w - 2 * self.border, h = self.item_h,
    }
end

-- Fades everything but the row, once, and keeps it (see Panel:paintFade)
function Choice:paintFade(bb)
    if not self.fade then
        if self.area then
            local a = self.area
            bb:lightenRect(a.x, a.y, a.w, a.h, FADE)
        else
            local r = self.row
            bb:lightenRect(0, 0, self.dimen.w, r.y, FADE)
            bb:lightenRect(0, r.y + r.h, self.dimen.w, self.dimen.h - r.y - r.h, FADE)
        end
        self.fade = Blitbuffer.new(self.dimen.w, self.dimen.h, bb:getType())
        self.fade:blitFrom(bb, 0, 0, 0, 0, self.dimen.w, self.dimen.h)
    else
        bb:blitFrom(self.fade, 0, 0, 0, 0, self.dimen.w, self.dimen.h)
    end
end

function Choice:paintTo(bb, x, y)
    self:paintFade(bb)
    local p = self.popup
    local border = self.border
    local radius = math.floor(dp(5.3) + border / 2)
    bb:paintRoundedRect(p.x, p.y, p.w, p.h, Theme.BLACK, radius)
    bb:paintRoundedRect(p.x + border, p.y + border, p.w - 2 * border, p.h - 2 * border, Theme.WHITE, math.max(0, radius - border))
    -- The pointer: a notch out of the left edge at the row
    if self.row then
        local tip = dp(7.4)
        local half = dp(7.4)
        for i = 0, tip do
            local span = math.floor(half * (tip - i) / tip)
            bb:paintRect(p.x - i, self.pointer_y - span, 1, 2 * span + 1, Theme.BLACK)
        end
    end
    local face = Theme.face("body")
    local radio = Theme.icon_size
    for i, c in ipairs(self.choices) do
        local r = self:itemRect(i)
        if not self.plain then
            Draw.icon(bb, c.icon or (c.checked and "radiobtn_checked" or "radiobtn"),
                Geom:new{ x = p.x + self.radio_x - math.floor(radio / 2), y = r.y, w = radio, h = r.h })
        end
        Draw.text(bb, c.text, face, Geom:new{ x = p.x + self.text_x, y = r.y, w = p.x + p.w - border - dp(10) - (p.x + self.text_x), h = r.h }, "left")
        if i < #self.choices then
            bb:paintRect(r.x + dp(15), r.y + r.h - 1, r.w - 2 * dp(15), 1, Theme.BLACK)
        end
        -- Only while pressed, redrawn a moment later (draw.lua, "Two device pitfalls", 2)
        if self.pressed == i then bb:invertRect(r.x, r.y, r.w, r.h - 1) end
    end
end

function Choice:show()
    UIManager:show(self)
    UIManager:setDirty(nil, "ui", self.dimen)
end

function Choice:onClose()
    UIManager:close(self)
    UIManager:setDirty(nil, "ui", self.dimen)
    if self.fade then
        self.fade:free()
        self.fade = nil
    end
    return true
end

function Choice:onTap(_, ges)
    local pos = ges.pos
    for i = 1, #self.choices do
        local r = self:itemRect(i)
        if pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h then
            self.pressed = i
            UIManager:setDirty(self, function() return "fast", r end)
            UIManager:forceRePaint()
            UIManager:scheduleIn(0.1, function()
                self:onClose()
                if self.on_choose then self.on_choose(i) end
            end)
            return true
        end
    end
    -- Anywhere else closes it unchanged
    return self:onCancel()
end

function Choice:onCancel()
    self:onClose()
    if self.on_cancel then self.on_cancel() end
    return true
end

return Choice
