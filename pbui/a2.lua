--[[--
PocketBook's A2 updates for things that follow the finger: a list being dragged, a slider.

KOReader's "a2" refreshes reach InkView as DynamicUpdate(), its general quick update. The
firmware's own lists and sliders use A2 proper while they move (its reader calls enterA2 and
exitA2 around a flick), through InkView's DynamicUpdateA2() and ExitUpdateA2(), which are
faster still. While a drag is under way, A2.begin() sends KOReader's "a2" refreshes there;
A2.finish() leaves A2 when it's let go, before the area is drawn properly.

Elsewhere, as in the emulator, it does nothing and "a2" stays KOReader's own.
]]

local Device = require("device")
local logger = require("logger")
local Screen = Device.screen

local A2 = {}

local inkview
local function getInkView()
    if inkview == nil then
        inkview = false
        if Device:isPocketBook() then
            local ok, lib = pcall(function()
                local ffi = require("ffi")
                ffi.cdef[[
                    void DynamicUpdateA2(int x, int y, int w, int h);
                    void ExitUpdateA2();
                    int IsInA2Update();
                ]]
                local iv = require("ffi/inkview")
                -- Fails now, rather than mid-drag, on firmware without them
                assert(iv.DynamicUpdateA2 and iv.ExitUpdateA2 and iv.IsInA2Update)
                return iv
            end)
            if ok then inkview = lib else logger.warn("pbui: no InkView A2 updates:", lib) end
        end
    end
    return inkview
end

-- In place of the framebuffer's refreshA2Imp: the rect is the screen's, in the rotated
-- blitbuffer's coordinates, as KOReader's InkView framebuffer gets them
local function refreshA2Imp(fb, x, y, w, h)
    local bb = fb.full_bb or fb.bb
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    x, y, w, h = bb:getPhysicalRect(x, y, w, h)
    inkview.DynamicUpdateA2(x, y, w, h)
end

local active = false
local own_imp

--- From now until finish(), "a2" refreshes are A2 updates.
function A2.begin()
    if active or not getInkView() then return end
    active = true
    own_imp = rawget(Screen, "refreshA2Imp")
    Screen.refreshA2Imp = refreshA2Imp
end

--- Back to KOReader's refreshes, out of A2.
function A2.finish()
    if not active then return end
    active = false
    Screen.refreshA2Imp = own_imp -- nil: the framebuffer's own again
    if inkview.IsInA2Update() ~= 0 then inkview.ExitUpdateA2() end
end

return A2
