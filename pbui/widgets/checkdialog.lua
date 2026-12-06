--[[--
The firmware's notice dialogs with a "do not show" box (dictionary mode's notice, note
mode's help): centred over the page faded, with × and the box. What's the same about them
is here; each lays out, paints and takes taps on its own content.

A subclass's layout(sw, sh) sets self.dialog (on the screen) and, relative to it,
self.close_rel and self.check_rel (or no box); freeContent() frees what layout made. Its
layoutTargets() (after layout) sets self.targets to what a tap takes, as Overlay's do; a
tap on none of them goes to onTapElse, which here leaves the dialog be.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Overlay = require("pbui/base/overlay")

local CheckDialog = Overlay:extend {
    -- Where the fade starts (under a toolbar)
    fade_top = 0,
    -- Called with the box's state each time it's ticked or unticked
    on_check = nil,
    -- Called with the box's state
    on_close = nil,
}

function CheckDialog:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    self:keys { Close = "Back" }
    self.checked = false
    self:layout(screen_w, screen_h)
    self:layoutTargets()
    self:listen { "tap" }
end

--- What a tap takes, in the order they're tried (none by default: a subclass's own onTap)
function CheckDialog:layoutTargets() end

--- A tap on none of the targets does nothing
function CheckDialog:onTapElse()
    return true
end

--- The target for ×, which shows a press; hit, if there is one, is the area that takes the tap
function CheckDialog:closeTarget(hit)
    return {
        id = "close",
        rect = self:abs(self.close_rel),
        hit = hit,
        action = function()
            self:onClose()
        end,
    }
end

--- The target for the box (and its text): ticks and unticks it, showing no press
function CheckDialog:checkTarget()
    return {
        rect = self:abs(self.check_rel),
        plain = true,
        action = function()
            self:toggleCheck()
        end,
    }
end

--- A rect relative to the dialog, on the screen.
function CheckDialog:abs(r)
    local d = self.dialog
    return Geom:new { x = d.x + r.x, y = d.y + r.y, w = r.w, h = r.h }
end

function CheckDialog:show()
    -- The page faded under it at once: opened plain, whatever colour is in the refresh
    self:showOver { faded = true }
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
