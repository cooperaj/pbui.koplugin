--[[--
The firmware's one-line input bar (drawn natively by it; measured from the `search` and
`bookmarks-tab-rename` captures): across the screen just above the keyboard, about
dp(56.5) high, over the page faded (#80FFFFFF): a box with a dp(1.38) border holding, for
search, the magnifier and a line, then the text (its hint in grey while empty); then × in a
cell of its own with a 1 px border. The keyboard's Enter takes the text; × or Back closes
it, and a tap on the page above it.

Renaming (a bookmark, a screenshot note): no magnifier, the name in BodyBold and all of it
selected (white on black), so that a key typed replaces it, as the firmware's.

Subclasses: search.lua's bar. on_enter(text) is called with the text, the bar closed first.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local InputText = require("ui/widget/inputtext")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Overlay = require("pbui/base/overlay")
local Patch = require("pbui/base/patch")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local InputBar = Overlay:extend {
    name = "pbui_input_bar",
    -- Gets taps beside the keyboard, as KOReader's input dialogs do
    is_always_active = true,
    text = "",
    hint = nil,
    -- An icon at the start, in a cell of its own (search's magnifier), or nil
    icon = nil,
    -- The text in bold, and all of it selected at first (renaming)
    bold = false,
    select_all = false,
    -- The keyboard's Enter key's label (keyboard.lua), or nil for its own
    enter_label = nil,
    -- Called with the text on Enter (or the icon); empty text isn't taken
    on_enter = nil,
}

function InputBar:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    self:keys { Close = "Back" }
    self.bar_h = dp(56.55)
    self.thick = dp(1.38)
    self.close_w = dp(50.11)
    self.box_w = screen_w - self.close_w
    self.icon_w = self.icon and dp(52.87) or 0
    local text_x = self.icon and dp(69.89) or dp(17)
    self.selected = self.select_all and (self.text or "") ~= ""
    self.input = InputText:new {
        text = self.text or "",
        hint = self.hint,
        face = Theme.face("body_large", self.bold),
        width = self.box_w - self.thick - text_x - dp(8),
        bordersize = 0,
        padding = 0,
        margin = 0,
        focused = true,
        scroll = false,
        parent = self,
        enter_callback = function()
            self:enter()
        end,
        pbui_enter_label = self.enter_label,
    }
    self:selectable()
    self[1] = self.input
    self.text_x = text_x
    self:place()
    self:listen { "tap" }
end

-- While the text is all selected, the first key replaces it (or deletes it)
function InputBar:selectable()
    local input = self.input
    Patch.wrap(input, "addChars", function(original, i, chars)
        if self.selected then
            self.selected = false
            i:setText("")
        end
        return original(i, chars)
    end)
    Patch.wrap(input, "delChar", function(original, i)
        if self.selected then
            self.selected = false
            i:setText("")
            UIManager:setDirty(self, "ui", self.bar)
            return
        end
        return original(i)
    end)
end

function InputBar:place()
    local keyboard = self.input:getKeyboardDimen()
    local kb_top = (keyboard and keyboard.h > 0) and (self.dimen.h - keyboard.h) or self.dimen.h
    -- The bar's last row is the keyboard's black top line, as the firmware's
    -- (`stock-keyboard`)
    local overlap = (keyboard and keyboard.h > 0) and 1 or 0
    self.bar =
        Geom:new { x = 0, y = kb_top - self.bar_h + overlap, w = self.dimen.w, h = self.bar_h }
    local input_h = self.input:getSize().h
    self.input_pos = { x = self.text_x, y = self.bar.y + math.floor((self.bar_h - input_h) / 2) }
    self.input.dimen = Geom:new {
        x = self.input_pos.x,
        y = self.input_pos.y,
        w = self.input:getSize().w,
        h = input_h,
    }
    self.close_rect = Geom:new { x = self.box_w, y = self.bar.y, w = self.close_w, h = self.bar_h }
    self.icon_rect = self.icon
            and Geom:new { x = 0, y = self.bar.y, w = self.icon_w, h = self.bar_h }
        or nil
    -- ×, then the icon (Enter, shows no press), as placed
    self.targets = {
        {
            id = true,
            rect = self.close_rect,
            action = function()
                self:onClose()
            end,
        },
    }
    if self.icon_rect then
        table.insert(self.targets, {
            rect = self.icon_rect,
            plain = true,
            action = function()
                self:enter()
            end,
        })
    end
end

function InputBar:paintTo(bb)
    if not self.faded then
        Draw.lighten(bb, 0, 0, self.dimen.w, self.bar.y, 0.5)
        self.faded = true
    end
    local bar, thickness = self.bar, self.thick
    Draw.fill(bb, bar.x, bar.y, bar.w, bar.h, Theme.WHITE)
    -- The box: the icon and a line, if any; the text
    bb:paintBorder(bar.x, bar.y, self.box_w, bar.h, thickness, Theme.BLACK)
    if self.icon then
        Draw.icon(
            bb,
            self.icon,
            Geom:new { x = bar.x + thickness, y = bar.y, w = self.icon_w - thickness, h = bar.h }
        )
        Draw.fill(bb, bar.x + self.icon_w, bar.y + thickness, 1, bar.h - 2 * thickness, Theme.BLACK)
    end
    self.input:paintTo(bb, self.input_pos.x, self.input_pos.y)
    -- All of it selected: white on black, as far as the text goes
    if self.selected then
        local w = Draw.textWidth(self.input:getText() or "", Theme.face("body_large", self.bold))
        local input_h = self.input:getSize().h
        Draw.invertRegion(
            bb,
            self.input_pos.x,
            self.input_pos.y,
            math.min(w, self.input:getSize().w),
            input_h
        )
    end
    -- ×, in a cell with a thin border
    local close_rect = self.close_rect
    -- (its lines level with the box's outer edges, `stock-keyboard`)
    Draw.fill(bb, close_rect.x, close_rect.y, close_rect.w, 1, Theme.BLACK)
    Draw.fill(bb, close_rect.x, close_rect.y + close_rect.h - 1, close_rect.w, 1, Theme.BLACK)
    Draw.fill(bb, close_rect.x + close_rect.w - 1, close_rect.y, 1, close_rect.h, Theme.BLACK)
    Draw.icon(bb, self.pressed and "close_inv" or "close", close_rect)
end

function InputBar:show()
    UIManager:show(self)
    self.input:onShowKeyboard()
    self:place()
    UIManager:setDirty(self, "ui")
end

function InputBar:close()
    if self.closed then return end
    self.closed = true
    self.input:onCloseKeyboard()
    UIManager:close(self, "ui")
    UIManager:setDirty(nil, "ui")
end

function InputBar:onClose()
    self:close()
    return true
end

--- Enter (or the icon): the text taken, unless it's empty.
function InputBar:enter()
    local text = self.input:getText() or ""
    if not text:match("%S") then return end
    self:close()
    if self.on_enter then self.on_enter(text) end
end

-- The page above it: leaves it, as the firmware's
function InputBar:onTapElse(pos)
    if pos.y < self.bar.y then return self:onClose() end
    return true
end

--- The bar for renaming (a bookmark, a screenshot note): the name in bold, all of it
--- selected; on_enter(text) with the new name. Returns the bar, shown.
function InputBar.rename(args)
    local bar =
        InputBar:new { text = args.text, bold = true, select_all = true, on_enter = args.on_enter }
    bar:show()
    return bar
end

return InputBar
