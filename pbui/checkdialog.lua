--[[--
The firmware's notice dialogs with a "do not show" box (dictionary mode's notice, note
mode's help): centred over the page faded, with × and the box. What's the same about them
is here; each lays out, paints and takes taps on its own content.

A subclass's layout(sw, sh) sets self.dialog (on the screen) and, relative to it,
self.close_rel and self.check_rel (or no box); freeContent() frees what layout made.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/draw")
local HighlightColor = require("pbui/highlightcolor")
local Overlay = require("pbui/overlay")

local CheckDialog = Overlay:extend{
    -- Where the fade starts (under a toolbar)
    fade_top = 0,
    -- Called with the box's state each time it's ticked or unticked
    on_check = nil,
    -- Called with the box's state
    on_close = nil,
}

function CheckDialog:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self:listen{ "tap" }
    self:keys{ Close = "Back" }
    self.checked = false
    self:layout(sw, sh)
end

--- A rect relative to the dialog, on the screen.
function CheckDialog:abs(r)
    local d = self.dialog
    return Geom:new{ x = d.x + r.x, y = d.y + r.y, w = r.w, h = r.h }
end

function CheckDialog:show()
    UIManager:show(self)
    -- Plain, not the HQ flash: the page beneath is only faded, even where it's drawn again
    -- with its colour in the same refresh (a menu closing as this opens: a margin icon's
    -- Delete note); its colour comes back when this closes
    HighlightColor.plainRefresh(self.dimen, true)
    UIManager:setDirty(self, "ui")
end

-- The page faded, at the first paint only (later ones are of the dialog's own parts)
function CheckDialog:paintFade(bb)
    if self.faded then return end
    Draw.lighten(bb, 0, self.fade_top, self.dimen.w, self.dimen.h - self.fade_top, 0.5)
    self.faded = true
end

function CheckDialog:paintClose(bb)
    Draw.icon(bb, self.pressed == "close" and "close_inv" or "close", self:abs(self.close_rel))
end

--- Ticks or unticks the box, and redraws it.
function CheckDialog:toggleCheck()
    self.checked = not self.checked
    if self.on_check then self.on_check(self.checked) end
    UIManager:setDirty(self, "ui", self:abs(self.check_rel))
    return true
end

function CheckDialog:freeContent() end

function CheckDialog:onClose()
    if self.closed then return true end
    self.closed = true
    UIManager:close(self, "ui")
    self:freeContent()
    if self.on_close then self.on_close(self.checked) end
    return true
end

return CheckDialog
