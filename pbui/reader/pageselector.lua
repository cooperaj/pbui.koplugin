--[[--
The firmware's go to page: the page's number in a bar over a number pad, at the bottom.
Reproduces PageSelector.qml; the pad, drawn natively, measured from `stock-quick-page`,
`stock-quick-page-landscape`.
Detail: SilverBullet Projects/pbui/Stock reader (Go to page)
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local T = require("ffi/util").template

local Draw = require("pbui/base/draw")
local Fade = require("pbui/base/fade")
local Overlay = require("pbui/base/overlay")
local PageLines = require("pbui/reader/pagelines")
local Theme = require("pbui/base/theme")
local _ = require("pbui/base/l10n")

local dp = Theme.dp

local KEY_BORDER = Blitbuffer.Color8(0xA3)
-- More digits than any book's pages, few enough to fit the bar
local MAX_DIGITS = 6

-- The pad: column, row and rows tall, from 0. The firmware draws the two keys beside 0 with
-- nothing on them.
local KEYS = {
    { digit = "1", col = 0, row = 0 },
    { digit = "2", col = 1, row = 0 },
    { digit = "3", col = 2, row = 0 },
    { digit = "4", col = 0, row = 1 },
    { digit = "5", col = 1, row = 1 },
    { digit = "6", col = 2, row = 1 },
    { digit = "7", col = 0, row = 2 },
    { digit = "8", col = 1, row = 2 },
    { digit = "9", col = 2, row = 2 },
    { col = 0, row = 3 },
    { digit = "0", col = 1, row = 3 },
    { col = 2, row = 3 },
    { id = "delete", icon = "keyboard_backspace", col = 3, row = 0, rows = 2 },
    { id = "enter", icon = "keyboard_return_in", black = true, col = 3, row = 2, rows = 2 },
}

local PageSelector = Overlay:extend {
    name = "pbui_page_selector",
    ui = nil,
    -- Called once it's closed, whether or not a page was chosen
    on_close = nil,
}

function PageSelector:init()
    local w, h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = w, h = h }
    self.fader = Fade.new(0x80 / 0xFF)
    self:keys { Close = "Back" }
    self.current = PageLines.label(self.ui, self.ui:getCurrentPage())
    self.text = self.current
    -- The number is all selected at first: the first key replaces it
    self.selected = true
    self:layout(w, h)
    self:listen { "tap" }
end

function PageSelector:layout(w, h)
    local gap, margin = dp(8.3), dp(8.7)
    -- As the firmware's keyboard, whose keys are shorter in landscape (keyboard.lua)
    local key_h = w > h and dp(44.6) or dp(55.6)
    local pad_y = h - (4 * key_h + 3 * gap + 2 * margin)
    local key_w = math.floor((w - 2 * margin - 3 * gap) / 4)

    local row_h = dp(56)
    self.bar = Geom:new { x = 0, y = pad_y - row_h, w = w, h = row_h + 2 }
    self.pad_y = pad_y
    self.panel = Geom:new { x = 0, y = self.bar.y, w = w, h = h - self.bar.y }
    local close_w = self.bar.h
    self.line_x = w - close_w - 1
    local close = Geom:new { x = self.line_x + 1, y = self.bar.y, w = close_w, h = self.bar.h }
    self.close_rect = close

    self.total = T(_("of %1"), PageLines.lastLabel(self.ui))
    local total_w = Draw.textWidth(self.total, Theme.face("body_large"))
    self.total_rect = Geom:new {
        x = self.line_x - dp(21) - total_w,
        y = self.bar.y,
        w = total_w,
        h = self.bar.h,
    }
    self.input_rect = Geom:new {
        x = dp(10),
        y = self.bar.y + dp(1),
        w = self.total_rect.x - 2 * dp(10),
        h = pad_y - self.bar.y - dp(1),
    }

    self.targets = {
        {
            id = "close",
            rect = close,
            action = function()
                self:onClose()
            end,
        },
    }
    self.pad = {}
    local half = math.floor(gap / 2)
    for i, key in ipairs(KEYS) do
        local rows = key.rows or 1
        local rect = Geom:new {
            x = margin + key.col * (key_w + gap),
            y = pad_y + margin + key.row * (key_h + gap),
            w = key_w,
            h = rows * key_h + (rows - 1) * gap,
        }
        self.pad[i] = { key = key, rect = rect }
        if key.digit or key.id then
            table.insert(self.targets, {
                id = key,
                rect = rect,
                -- The gaps go to the keys beside them
                hit = Geom:new {
                    x = rect.x - half,
                    y = rect.y - half,
                    w = rect.w + gap,
                    h = rect.h + gap,
                },
                action = function()
                    self:pressKey(key, rect)
                end,
            })
        end
    end
end

function PageSelector:paintBar(bb)
    local bar, face = self.bar, Theme.face("body_large", true)
    -- Qt's line for BodyL, tighter than KOReader's: the selection's height
    local line_h = dp(25.7)
    local input = self.input_rect
    local text_w = self.text ~= "" and Draw.textWidth(self.text, face) or 0
    local text_y = bar.y + math.floor((bar.h - line_h) / 2)
    if self.text ~= "" then
        Draw.text(
            bb,
            self.text,
            face,
            Geom:new { x = input.x, y = text_y, w = input.w, h = line_h },
            "left"
        )
    end
    if self.selected then
        Draw.invertRegion(bb, input.x, text_y, math.min(text_w, input.w), line_h)
    else
        Draw.fill(bb, input.x + text_w, text_y, dp(1), line_h, Theme.BLACK)
    end
    Draw.text(bb, self.total, Theme.face("body_large"), self.total_rect, "left", Theme.GREY)
    Draw.icon(bb, self.pressed == "close" and "close_inv" or "close", self.close_rect)
    -- The bar's lines, over the icon's own background
    Draw.fill(bb, bar.x, bar.y, bar.w, dp(1), Theme.BLACK)
    Draw.fill(bb, self.line_x, bar.y, 1, self.pad_y - bar.y, Theme.BLACK)
    Draw.fill(bb, bar.x, self.pad_y, bar.w, 1, Theme.BLACK)
end

function PageSelector:paintKey(bb, key, rect)
    local radius = dp(1.84)
    local color, fill = KEY_BORDER, Theme.WHITE
    if key.black then
        color, fill = Theme.BLACK, Theme.BLACK
    end
    Draw.roundedBox(bb, rect.x, rect.y, rect.w, rect.h, radius, color, fill)
    if key.icon then
        Draw.icon(bb, key.icon, rect)
    elseif key.digit then
        Draw.text(bb, key.digit, Theme.face("body_large", true), rect)
    end
    if self.pressed == key then
        Draw.pressedOutline(bb, rect, radius, key.black and Theme.WHITE or Theme.BLACK)
    end
end

function PageSelector:paintTo(bb)
    self.fader:paint(bb, Geom:new { x = 0, y = 0, w = self.dimen.w, h = self.bar.y })
    local panel = self.panel
    Draw.fill(bb, panel.x, panel.y, panel.w, panel.h, Theme.WHITE)
    self:paintBar(bb)
    for _index, key in ipairs(self.pad) do
        self:paintKey(bb, key.key, key.rect)
    end
end

function PageSelector:pressKey(key, rect)
    self:redraw(rect, "fast")
    if key.id == "enter" then return self:choose() end
    if key.id == "delete" then
        self.text = self.selected and "" or self.text:sub(1, -2)
    elseif self.selected then
        self.text = key.digit
    elseif #self.text < MAX_DIGITS then
        self.text = self.text .. key.digit
    end
    self.selected = false
    self:redraw(self.input_rect, "fast")
end

--- Enter: to the page typed. Nothing typed is left alone; a number with no page to go
--- to (a book whose page labels are all words) is selected, to type another.
function PageSelector:choose()
    if self.text == "" then return end
    if self.text == self.current then return self:onClose() end
    local page = PageLines.pageOf(self.ui, self.text)
    if not page then
        self.selected = true
        self:redraw(self.input_rect, "fast")
        return
    end
    self:close()
    if page ~= self.ui:getCurrentPage() then
        if self.ui.link then self.ui.link:addCurrentLocationToStack() end
        self.ui:handleEvent(Event:new("GotoPage", page))
    end
    if self.on_close then self.on_close() end
end

function PageSelector:show()
    self:showOver { faded = true }
end

--- Closes it without calling on_close, as main.lua does when the screen turns.
function PageSelector:close()
    if self.closed then return end
    self.closed = true
    UIManager:close(self, "ui", self.dimen)
end

function PageSelector:onClose()
    self:close()
    if self.on_close then self.on_close() end
    return true
end

function PageSelector:onCloseWidget()
    self.fader:free()
end

-- A tap on the page above closes it. The firmware's ignores it; closing is kinder
function PageSelector:onTapElse(pos)
    if pos.y < self.bar.y then return self:onClose() end
    return true
end

return PageSelector
