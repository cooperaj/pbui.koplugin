--[[--
The base of the plugin's own screens and dialogs, drawn over the reader: an InputContainer
that doesn't cover the whole screen (KOReader still draws what's beneath) unless a
subclass says so.
]]

local Device = require("device")
local Geom = require("ui/geometry")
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

--- Takes the named gestures ("tap", "hold_pan"...) anywhere over self.dimen, each as its
--- event (onTap, onHoldPan...). An overlay with targets or a controlAt of its own also
--- takes "touch", to show a press as the finger comes down. So the targets must be built
--- before this is called.
function Overlay:listen(gestures)
    local events = {}
    for _i, gesture in ipairs(gestures) do
        -- "hold_pan" -> "HoldPan"
        local name = gesture:gsub("^%l", string.upper):gsub("_(%l)", string.upper)
        events[name] = { GestureRange:new { ges = gesture, range = self.dimen } }
    end
    if self.targets or self.controlAt ~= Overlay.controlAt then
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
-- and tapControl(pos) presses it through pressControl, without drawing the press again. Any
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

function Overlay:onTouch(_args, ges)
    self:letGoTouch()
    local control = self:controlAt(ges.pos)
    if not control or control.tap_only then return false end
    local set, rect = control.set, control.rect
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

-- Whatever comes after the touch ends its press: the tap through pressControl (or, tapping
-- no control, here), anything else at once
function Overlay:onGesture(event)
    if self.touched and event.ges ~= "touch" and event.ges ~= "tap" then self:letGoTouch() end
    -- Looked up each time: KOReader swaps it for a filtered one to ignore touch input
    local handled = InputContainer.onGesture(self, event)
    if event.ges == "tap" then self:letGoTouch() end
    return handled
end

--- A control's (Overlay.control) pressed look, then its action: set(true) and rect drawn at
--- once ("fast"), then after press_delay, set(false) and the action, which may take a
--- while. A control already shown pressed since the touch isn't drawn again, and waits only
--- what's left of press_delay.
function Overlay:pressControl(c)
    local set, rect, action = c.set, c.rect, c.action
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

--- Presses the control under pos (controlAt), if any. True if there was one.
function Overlay:tapControl(pos)
    local c = self:controlAt(pos)
    if not c then return false end
    return self:pressControl(c)
end

--- pressControl for a control whose id shows in self.pressed meanwhile.
function Overlay:press(id, rect, action)
    return self:pressControl(Overlay.control(self, "pressed", id, rect, action))
end

-- Targets ---------------------------------------------------------------------------------
-- A screen's tap targets, listed once where it lays out: self.targets, each
--   { id, rect, action, hit, enabled, plain, tap_only, field }
-- id and rect are the pressed look (self[field or "pressed"] = id, rect redrawn), action what runs
-- after it. hit is the area that takes the tap where it isn't the rect (a cell round an
-- icon; pad it in when it's laid out, not per tap). enabled(), if there is one, says
-- whether the target is live now; a state that changes between layouts is asked for each
-- tap, not rebuilt. plain: no pressed look, the action (given pos) runs at once. tap_only:
-- pressed on the tap, not on touch. Where targets overlap, the first listed takes the tap,
-- so list them in the order they're tried (Geom:intersectWith takes a point strictly inside
-- a rect, edges out, so a pixel on two rects' shared edge is in neither). Touch and tap
-- read the same list: a screen with targets needs no controlAt or onTap of its own, only
-- an onTapElse(pos) for what's left (the list's rows, the slider, a tap elsewhere to
-- close), which they try after the targets.

--- rect as a hit area that takes the pixels the rect covers, edges in at the left and top
--- and out at the right and bottom (Geom:intersectWith leaves a point's own pixel at the
--- left and top edges out, so it starts a pixel before the first pixel it takes).
function Overlay.halfOpen(rect)
    return Geom:new { x = rect.x - 1, y = rect.y - 1, w = rect.w + 1, h = rect.h + 1 }
end

--- The first live target whose area holds pos.
function Overlay:targetAt(pos)
    for _i, t in ipairs(self.targets or {}) do
        if (not t.enabled or t.enabled()) and pos:intersectWith(t.hit or t.rect) then return t end
    end
end

-- The control (Overlay.control) that shows target t's press
local function targetControl(self, t)
    local c = Overlay.control(self, t.field or "pressed", t.id, t.rect, t.action)
    c.tap_only = t.tap_only
    return c
end

--- The control (Overlay.control) for the target under pos that shows a press, for touch
--- and tap alike.
function Overlay:controlAt(pos)
    local t = self:targetAt(pos)
    if not t or t.plain then return nil end
    return targetControl(self, t)
end

--- Takes a tap on a target: its press, then its action, or at once for a plain one.
--- True if there was a target there.
function Overlay:tapTarget(pos)
    local target = self:targetAt(pos)
    if not target then return false end
    if target.plain then
        target.action(pos)
        return true
    end
    return self:pressControl(targetControl(self, target))
end

--- Gives class (a part of a screen that isn't an Overlay: a tab's list, a panel) the target
--- lookups, so it too can list self.targets and have the screen ask it for its controls.
--- The screen presses them (pressControl); a part's own controlAt may be written over it.
function Overlay.withTargets(class)
    class.targetAt = class.targetAt or Overlay.targetAt
    class.controlAt = class.controlAt or Overlay.controlAt
    return class
end

function Overlay:onTap(_args, ges)
    if self:tapTarget(ges.pos) then return true end
    return self.onTapElse ~= nil and self:onTapElse(ges.pos) or false
end

-- Night mode draws the screen beneath again in the other colours: a fade kept of it
-- (pbui/base/fade.lua) is out of date
function Overlay:onToggleNightMode()
    if self.fader then self.fader:free() end
end
Overlay.onSetNightMode = Overlay.onToggleNightMode

return Overlay
