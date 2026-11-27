--[[--
KOReader's night mode kept the same as the PocketBook's own dark mode (the system panel's
DARKmode, `screen_mode_inverted` in global.cfg), both ways:
- when a book opens, and when the device wakes, KOReader takes the system's setting;
- whenever KOReader's night mode changes (its menu, the plugin's panel, auto warmth's
  schedule), the system's is set the same, so going back to the system isn't a sudden
  change.

While the system's panel is open over KOReader, its dark mode is checked a few times a
second and taken at once (watch), rather than only when KOReader is back in front.

libinkview exports the system's setting, though its headers don't (6.10, from its
disassembly), as it does the light's Auto flags (light.lua):
- `int hw_is_screen_mode_inverted(void)`: non-zero when dark, from the shared state InkView
  maps for its apps;
- `void hw_set_screen_mode_inverted(int)`: sets it there and tells the firmware's daemon
  (IPC 0x115), which saves it.
Like those, they only work inside an InkView app such as KOReader. Elsewhere, or on firmware
without them, nothing is synced.

KOReader's side goes through its own DeviceListener: every change of night mode ends in
onToggleNightMode (onSetNightMode and auto warmth go through it), which is wrapped to set
the system's after it; taking the system's setting calls the reader's onSetNightMode
directly, not the SetNightMode event, which auto warmth answers with a warning dialog.
]]

local Device = require("device")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local SystemNight = {}

-- The firmware's functions, or false
local system
local function getSystem()
    -- Tests give a stand-in for the firmware's functions
    if SystemNight.stand_in then return SystemNight.stand_in end
    if system == nil then
        system = false
        if Device:isPocketBook() then
            local ok, lib = pcall(function()
                local ffi = require("ffi")
                local iv = require("ffi/inkview")
                ffi.cdef[[
                    int hw_is_screen_mode_inverted(void);
                    void hw_set_screen_mode_inverted(int);
                ]]
                -- Indexing looks each up, so a firmware without them fails here
                assert(iv.hw_is_screen_mode_inverted and iv.hw_set_screen_mode_inverted)
                return iv
            end)
            if ok then system = lib else logger.warn("pbui: no firmware dark mode:", lib) end
        end
    end
    return system
end

--- The system's dark mode, or nil where there's none to read
function SystemNight.system()
    local iv = getSystem()
    if not iv then return nil end
    return iv.hw_is_screen_mode_inverted() ~= 0
end

-- The system's dark mode set as KOReader's night mode is now
local function tellSystem()
    local iv = getSystem()
    if not iv then return end
    local night = G_reader_settings:isTrue("night_mode")
    if (iv.hw_is_screen_mode_inverted() ~= 0) ~= night then
        iv.hw_set_screen_mode_inverted(night and 1 or 0)
        logger.info("pbui: system dark mode set", night)
    end
end

--- KOReader's night mode set as the system's is, if they differ
function SystemNight.follow(ui)
    local dark = SystemNight.system()
    if dark == nil or dark == G_reader_settings:isTrue("night_mode") then return end
    logger.info("pbui: night mode follows the system's dark mode", dark)
    local listener = ui and ui.devicelistener
    if listener then
        listener:onSetNightMode(dark)
    end
end

-- While the system's panel is open over KOReader (systempanel.lua), checked this often, so
-- a dark mode changed in it is KOReader's before the panel closes: taken only on coming
-- back, the page showed light for a moment first
SystemNight.WATCH_S = 0.25
-- And for no longer than this, should KOReader not hear that it's back
SystemNight.WATCH_MAX_S = 300

local watch

--- Watches the system's dark mode while its panel is open, until KOReader's back (stop)
function SystemNight.watch(ui)
    if not getSystem() then return end
    SystemNight.stop()
    local checks = math.floor(SystemNight.WATCH_MAX_S / SystemNight.WATCH_S)
    watch = function()
        SystemNight.follow(ui)
        checks = checks - 1
        if checks > 0 then UIManager:scheduleIn(SystemNight.WATCH_S, watch) else watch = nil end
    end
    UIManager:scheduleIn(SystemNight.WATCH_S, watch)
end

function SystemNight.stop()
    if watch then
        UIManager:unschedule(watch)
        watch = nil
    end
end

--- Wraps KOReader's night mode changes (once), and takes the system's setting
function SystemNight.install(ui)
    if not getSystem() then return end
    local DeviceListener = require("device/devicelistener")
    if not DeviceListener.pbui_system_night then
        DeviceListener.pbui_system_night = true
        local own = DeviceListener.onToggleNightMode
        DeviceListener.onToggleNightMode = function(...)
            local r = own(...)
            tellSystem()
            return r
        end
    end
    SystemNight.follow(ui)
end

return SystemNight
