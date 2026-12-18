--[[--
PocketBook's A2 updates for things that follow the finger: a list being dragged, a slider.
Elsewhere, as in the emulator, it does nothing and "a2" stays KOReader's own.
Detail: SilverBullet Projects/pbui/Drawing and refresh (A2 while dragging)
]]

local Device = require("device")
local InkView = require("pbui/base/inkview")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local Screen = Device.screen

local A2 = {
    GAP = 0.15, -- seconds between A2 updates (faster ones crashed the display driver)
}

local inkview -- the library, once begin() has loaded it
local function getInkView()
    -- Checked now, rather than mid-drag, on firmware without them
    inkview = InkView.load(
        "A2 updates",
        [[
        void DynamicUpdateA2(int x, int y, int w, int h);
        void ExitUpdateA2();
        int IsInA2Update();
    ]]
    )
    return inkview
end

local active = false
local own_imp
local last_sent -- time of the last DynamicUpdateA2
local pending -- {x, y, w, h}, physical: waiting for its GAP

local function send(x, y, w, h)
    last_sent = time.now()
    inkview.DynamicUpdateA2(x, y, w, h)
end

local function exitA2()
    if inkview.IsInA2Update() ~= 0 then inkview.ExitUpdateA2() end
end

-- The firmware's NEON routines these updates run (libhwconfig's epdc_neon_*) don't keep
-- d8-d15 as the ARM ABI requires, and JIT traces keep values there across C calls: kept
-- interpreted, so no trace spans them (koreader-base #2634 does the same for KOReader's own)
jit.off(send)
jit.off(exitA2)

local function sendPending()
    if not (active and pending) then return end
    local p = pending
    pending = nil
    send(p[1], p[2], p[3], p[4])
end

-- In place of the framebuffer's refreshA2Imp: the rect is the screen's, in the rotated
-- blitbuffer's coordinates, as KOReader's InkView framebuffer gets them
local function refreshA2Imp(fb, x, y, w, h)
    local bb = fb.full_bb or fb.bb
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    x, y, w, h = bb:getPhysicalRect(x, y, w, h)
    local wait = last_sent and A2.GAP - time.to_s(time.now() - last_sent) or 0
    if wait <= 0 and not pending then
        send(x, y, w, h)
        return
    end
    if pending then
        local x1 = math.min(x, pending[1])
        local y1 = math.min(y, pending[2])
        local x2 = math.max(x + w, pending[1] + pending[3])
        local y2 = math.max(y + h, pending[2] + pending[4])
        pending[1], pending[2], pending[3], pending[4] = x1, y1, x2 - x1, y2 - y1
    else
        pending = { x, y, w, h }
        UIManager:scheduleIn(math.max(wait, 0), sendPending)
    end
end

--- From now until finish(), "a2" refreshes are A2 updates.
function A2.begin()
    if active or not getInkView() then return end
    active = true
    own_imp = rawget(Screen, "refreshA2Imp")
    Screen.refreshA2Imp = refreshA2Imp
end

--- True between begin() and finish() where A2 is real (on the device).
function A2.active()
    return active
end

--- Back to KOReader's refreshes, out of A2.
function A2.finish()
    if not active then return end
    active = false
    -- What was waiting is drawn properly by the refresh that follows
    if pending then
        UIManager:unschedule(sendPending)
        pending = nil
    end
    Screen.refreshA2Imp = own_imp -- nil: the framebuffer's own again
    exitA2()
end

return A2
