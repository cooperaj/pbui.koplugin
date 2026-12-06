--[[--
The base of the plugin's own screens and dialogs, drawn over the reader: an InputContainer
that doesn't cover the whole screen (KOReader still draws what's beneath) unless a
subclass says so.
]]

local Device = require("device")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local time = require("ui/time")

local HighlightColor = require("pbui/device/highlightcolor")

local Overlay = InputContainer:extend {
    covers_fullscreen = false,
    press_delay = 0.1, -- seconds the pressed look shows before the action
}

--- Shows an overlay that covers the screen over the page (a popup menu, a dialog), its
--- opening refresh plain rather than the colour PocketBooks' HQ flash for the colour
--- beneath (highlightcolor.lua's rules): what's beneath is only dimmed or faded, and its
--- colour is refreshed properly when the overlay closes, soon after. args.faded: the page
--- is faded under it at once, so even colour drawn in the same refresh (a menu closing as
--- this opens: a margin icon's Delete note) goes plain; without it, colour of the
--- overlay's own (a menu's colour swatches) still gets HQ.
function Overlay:showOver(args)
    UIManager:show(self)
    HighlightColor.plainRefresh(self.dimen, args and args.faded)
    UIManager:setDirty(self, "ui", self.dimen)
end

-- "hold_pan" -> "HoldPan"
local function eventName(gesture)
    return (gesture:gsub("^%l", string.upper):gsub("_(%l)", string.upper))
end

--- Takes the named gestures ("tap", "hold_pan"...) anywhere over self.dimen, each as its
--- event (onTap, onHoldPan...). An overlay with a controlAt also takes "touch", to show
--- a press as the finger comes down.
function Overlay:listen(gestures)
    local events = {}
    for _i, gesture in ipairs(gestures) do
        events[eventName(gesture)] = { GestureRange:new { ges = gesture, range = self.dimen } }
    end
    if self.controlAt then
        events.Touch = { GestureRange:new { ges = "touch", range = self.dimen } }
    end
    self.ges_events = events
end

--- On devices with keys, sends each event for its group of keys: keys{ Close = "Back",
--- NextPage = "PgFwd" } (the groups are Device.input.group's).
function Overlay:keys(events)
    if not Device:hasKeys() then return end
    local key_events = {}
    for event, group in pairs(events) do
        key_events[event] = { { Device.input.group[group] } }
    end
    self.key_events = key_events
end

--- What the overlay draws on, redrawn by default: the whole widget, unless a subclass
--- covers less.
function Overlay:redrawArea()
    return self.dimen
end

--- Redraws rect (by default the overlay's area) with refresh mode (by default "ui").
function Overlay:redraw(rect, mode)
    UIManager:setDirty(self, function()
        return mode or "ui", rect or self:redrawArea()
    end)
end

-- Controls, pressed on touch ------------------------------------------------------------
-- KOReader only knows a tap once the finger is lifted; the firmware's buttons show the
-- press as the finger comes down. An overlay that defines controlAt(pos), giving the
-- control under pos (Overlay.control) or nil, has that control drawn pressed on touch,
-- and tapControl(pos) presses it through pressWith, without drawing the press again. Any
-- other gesture (a drag, a swipe, a hold) lets it go. The overlay's parts (a tab's list,
-- say) give their controls the same way, for the overlay's controlAt to ask. A list's
-- rows are tap only (Overlay.tapOnly): a drag to scroll so often starts on one that its
-- press on touch only flickers.

--- A pressable control: rect, the action, and its pressed look as owner[field] = value
--- while pressed.
function Overlay.control(owner, field, value, rect, action)
    return {
        set = function(on)
            owner[field] = on and value or nil
        end,
        rect = rect,
        action = action,
    }
end

--- A control pressed on the tap only, not on touch.
function Overlay.tapOnly(c)
    c.tap_only = true
    return c
end

-- How long a press shown on touch waits for its gesture before letting go by itself
local TOUCH_LET_GO = 3

function Overlay:onTouch(_, ges)
    self:letGoTouch()
    local c = self:controlAt(ges.pos)
    if not c or c.tap_only then return false end
    local set, rect = c.set, c.rect
    local touched = { set = set, rect = rect, at = time.now() }
    touched.let_go = function()
        if self.touched == touched then self:letGoTouch() end
    end
    self.touched = touched
    set(true)
    UIManager:setDirty(self, function()
        return "fast", rect
    end)
    UIManager:scheduleIn(TOUCH_LET_GO, touched.let_go)
    return true
end

--- Lets go of the press shown on touch, if any, redrawn unless the overlay has closed.
function Overlay:letGoTouch()
    local touched = self.touched
    if not touched then return end
    self.touched = nil
    UIManager:unschedule(touched.let_go)
    touched.set(false)
    if UIManager:isWidgetShown(self) then
        UIManager:setDirty(self, function()
            return "fast", touched.rect
        end)
    end
end

-- Whatever comes after the touch ends its press: the tap through pressWith (or, tapping
-- no control, here), anything else at once
function Overlay:onGesture(ev)
    if self.touched and ev.ges ~= "touch" and ev.ges ~= "tap" then self:letGoTouch() end
    -- Looked up each time: KOReader swaps it for a filtered one to ignore touch input
    local handled = InputContainer.onGesture(self, ev)
    if ev.ges == "tap" then self:letGoTouch() end
    return handled
end

--- A control's pressed look, then its action: set(true) and rect drawn at once ("fast"),
--- then after press_delay, set(false) and the action, which may take a while. A control
--- already shown pressed since the touch isn't drawn again, and waits only what's left
--- of press_delay.
function Overlay:pressWith(set, rect, action)
    local delay = self.press_delay
    local touched = self.touched
    if touched and touched.rect == rect then
        self.touched = nil
        UIManager:unschedule(touched.let_go)
        delay = math.max(0, delay - time.to_s(time.since(touched.at)))
    else
        self:letGoTouch()
        set(true)
        UIManager:setDirty(self, function()
            return "fast", rect
        end)
        UIManager:forceRePaint()
    end
    UIManager:scheduleIn(delay, function()
        set(false)
        action()
    end)
    return true
end

--- pressWith for a control (Overlay.control).
function Overlay:pressControl(c)
    return self:pressWith(c.set, c.rect, c.action)
end

--- Presses the control under pos (controlAt), if any. True if there was one.
function Overlay:tapControl(pos)
    local c = self.controlAt and self:controlAt(pos)
    if not c then return false end
    return self:pressControl(c)
end

--- pressWith, the pressed control's id in self.pressed meanwhile.
function Overlay:press(id, rect, action)
    return self:pressControl(Overlay.control(self, "pressed", id, rect, action))
end

-- Night mode draws the screen beneath again in the other colours: a fade kept of it
-- (pbui/base/fade.lua) is out of date
function Overlay:onToggleNightMode()
    if self.fader then self.fader:free() end
end
Overlay.onSetNightMode = Overlay.onToggleNightMode

return Overlay
