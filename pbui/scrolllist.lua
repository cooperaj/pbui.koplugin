--[[--
What the plugin's scrolling lists share, as the firmware's lists look: given to a list's
class by ScrollList.into(class).

A list has self.body (its rect), self.scroll (a DragScroll) and self.screen (the overlay
it's in, for pressWith and redraw). Then:

- onPan, onPanRelease, onSwipe and cancel go to the scroll;
- paintPager(bb, content_h) draws the page buttons and a scroll bar stopping above them, if
  the content is taller than the body; pagerAt(pos) is the one under pos, as a control
  (Overlay.control) scrolling a screenful;
- with buttonText() giving the text of the rounded button along the bottom (or nil),
  paintButton(bb) draws it and buttonAt(pos, action) is it under pos, as a control;
- paintEmpty(bb, parts) shows the message for no rows.
]]

local Geom = require("ui/geometry")
local TextBoxWidget = require("ui/widget/textboxwidget")

local Draw = require("pbui/draw")
local Overlay = require("pbui/overlay")
local PageButtons = require("pbui/pagebuttons")
local Theme = require("pbui/theme")

local dp = Theme.dp
local fd = Theme.fromDesign

local ScrollList = {}

function ScrollList:onPan(ges) self.scroll:onPan(ges) end
function ScrollList:onPanRelease() self.scroll:onPanRelease() end
function ScrollList:onSwipe(ges) return self.scroll:onSwipe(ges) end
function ScrollList:cancel() if self.scroll then self.scroll:cancel() end end

--- The page buttons and the scroll bar, if the content (content_h high) overflows.
function ScrollList:paintPager(bb, content_h)
    local b = self.body
    self.page_buttons = nil
    if content_h <= b.h then return end
    self.page_buttons = PageButtons:new(b)
    self.page_buttons:paintTo(bb, self.pressed_page)
    self.scroll:paintBar(bb, Geom:new{ x = b.x, y = b.y, w = b.w, h = b.h - self.page_buttons.h - dp(2.16) })
end

--- The page button under pos, if any: a control scrolling a screenful up or down.
function ScrollList:pagerAt(pos)
    if not self.page_buttons then return nil end
    local which = self.page_buttons:hit(pos)
    if not which then return nil end
    local rect = which == "up" and self.page_buttons.up or self.page_buttons.down
    return Overlay.control(self, "pressed_page", which, rect, function()
        local step = self.body.h - self.page_buttons.h
        self.scroll:scrollTo(self.scroll.offset + (which == "up" and -1 or 1) * step, "partial")
    end)
end

function ScrollList:buttonText() return nil end

-- The button between the page buttons (RoundedCornerTextButton): as high as them, a
-- dp(27) gap each side, its top corners rounded, running off the bottom; its text in
-- capitals. White on black while pressed.
function ScrollList:buttonRect()
    local text = self:buttonText()
    if not text then return nil end
    local b = self.body
    local h = PageButtons.height()
    local w = b.w - 2 * dp(82) - 2 * dp(27)
    return Geom:new{ x = b.x + math.floor((b.w - w) / 2), y = b.y + b.h - h, w = w, h = h }, text
end

function ScrollList:paintButton(bb)
    local rect, text = self:buttonRect()
    if not rect then return end
    local pressed = self.pressed_button
    Draw.topRoundedBox(bb, rect, dp(5.4), Theme.BLACK, pressed and Theme.BLACK or Theme.WHITE)
    Draw.text(bb, text:upper(), Theme.face("body"), rect, nil, pressed and Theme.WHITE or Theme.BLACK)
end

--- The button along the bottom, if pos is on it: a control running action.
function ScrollList:buttonAt(pos, action)
    local rect = self:buttonRect()
    if not (rect and pos:intersectWith(rect)) then return nil end
    return Overlay.control(self, "pressed_button", true, rect, action)
end

--- The message for an empty list, centred a little above the middle: parts, each
--- { text, bold }, a gap after the first. Returns where it starts, for an icon above it.
function ScrollList:paintEmpty(bb, parts)
    local b = self.body
    local side = fd(140)
    local w = b.w - 2 * side
    local top = b.y + math.floor(b.h / 2) - dp(40)
    local y = top
    for i, part in ipairs(parts) do
        if part[1] and part[1] ~= "" then
            local tb = TextBoxWidget:new{ text = part[1], face = Theme.face("body", part[2]), width = w, alignment = "center" }
            tb:paintTo(bb, b.x + side, y)
            y = y + tb:getSize().h + (i == 1 and dp(10) or 0)
            tb:free()
        end
    end
    return top
end

--- Gives class these, where it hasn't its own.
function ScrollList.into(class)
    for name, fn in pairs(ScrollList) do
        if name ~= "into" and class[name] == nil then class[name] = fn end
    end
    return class
end

return ScrollList
