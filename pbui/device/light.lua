--[[--
The frontlight's Auto settings, as the system panel's Auto boxes show them.

On a PocketBook they're the firmware's own: the same flags its control panel sets, so the
firmware keeps managing the light while KOReader runs (on exit, though, the system panel
puts its own back: see below).
KOReader already shares the brightness and warmth with the firmware (its PocketBook powerd
reads and sets them through InkView), but it knows nothing of the Auto flags, so with them
on, a change made in KOReader is undone on exit, sometimes far from where it was.

libinkview exports them, though its headers don't (6.10, from its disassembly):

- `int hw_is_frontlight_auto_supported(void)`: 1 if the device has a light sensor, else 2
  with device.cfg's support_fl_time (brightness by the time of day), else 0.
- `int hw_is_frontlight_auto(void)`, `int hw_is_frontlight_color_auto(void)`: non-zero
  when on (the colour one returns its bit, 2).
- `void hw_set_frontlight_auto_enabled(int)`, `void hw_set_frontlight_color_auto_enabled(int)`:
  set the flag in the firmware's shared state and tell its daemon (IPC 0x11b).
- `int hw_is_frontlight_color_supported(void)`: whether the light has a colour (warmth).

They read the shared state InkView maps for its apps (as GetFrontlightEnabled, which
KOReader calls, does), so they only work inside an InkView app like KOReader.

The firmware treats an app's Auto changes as the app's own: the system panel keeps its own
Auto settings and puts them back when the app exits (nothing is written to a file), while a
brightness or warmth set meanwhile is kept (it's saved as FrontLightLastState and
FrontLightLastColor in global.cfg). So Auto turned off in KOReader and the light lowered
comes back on exit as Auto on at the lower level, until Auto is toggled in the system
panel. The firmware's own slideshow (digital_frame.app) does the same; it's left as it is.
While Auto is on, the firmware's SetFrontlightState only stores a brightness, not applies it.

Elsewhere, or on firmware without them, brightness has no Auto (KOReader has none), and
warmth's is KOReader's auto warmth plugin.
]]

local InkView = require("pbui/base/inkview")
local Options = require("pbui/base/options")

local Light = {}

-- The firmware's functions, or false
local function getSystem()
    return InkView.load(
        "frontlight Auto",
        [[
        int hw_is_frontlight_auto_supported(void);
        int hw_is_frontlight_color_supported(void);
        int hw_is_frontlight_auto(void);
        int hw_is_frontlight_color_auto(void);
        void hw_set_frontlight_auto_enabled(int);
        void hw_set_frontlight_color_auto_enabled(int);
    ]]
    )
end

-- hw_is_frontlight_auto_supported()'s value for brightness by the time of day
local AUTO_BY_TIME = 2
-- KOReader's auto warmth: its modes (the one to turn on with when none was used before is
-- Options.autowarmthMode's, the sun's times for the location set in its menu)
-- (the sun's times, for the location set in its menu)
local AUTOWARMTH_OFF = 0

local function autowarmth(ui)
    local aw = ui and ui.autowarmth
    if aw and aw.onAutoWarmthMode and aw.activate ~= nil then return aw end
end

--- Whether the firmware's Auto settings are the ones shown (else KOReader's, if any).
function Light.isSystem()
    return getSystem() and true or false
end

--- Whether the control ("brightness" or "warmth") has an Auto box.
function Light.hasAuto(id, ui)
    local system = getSystem()
    if system then
        if id == "brightness" then return system.hw_is_frontlight_auto_supported() ~= 0 end
        return system.hw_is_frontlight_color_supported() ~= 0
    end
    return id == "warmth" and autowarmth(ui) ~= nil
end

function Light.isAuto(id, ui)
    local system = getSystem()
    if system then
        if id == "brightness" then return system.hw_is_frontlight_auto() ~= 0 end
        return system.hw_is_frontlight_color_auto() ~= 0
    end
    local aw = id == "warmth" and autowarmth(ui)
    return aw and aw.activate ~= AUTOWARMTH_OFF and aw.control_warmth and true or false
end

--- Whether the status bar's lamp shows its A (the theme's panel_lamp_auto), as InkView's
--- own bar decides it (6.11's iv_update_panel): brightness on Auto by the time of day. Auto
--- by a light sensor, or warmth's, keeps the plain lamp.
function Light.isStatusAuto()
    local system = getSystem()
    return system
            and system.hw_is_frontlight_auto_supported() == AUTO_BY_TIME
            and system.hw_is_frontlight_auto() ~= 0
        or false
end

-- KOReader's auto warmth set to stop managing the warmth: it keeps managing night mode if
-- it does that too, else it's turned off, its mode kept for turning it on again
local function yieldAutowarmth(ui)
    local auto_warmth = autowarmth(ui)
    if
        not (auto_warmth and auto_warmth.activate ~= AUTOWARMTH_OFF and auto_warmth.control_warmth)
    then
        return
    end
    if auto_warmth.control_nightmode then
        auto_warmth.control_warmth = false
        G_reader_settings:makeFalse("autowarmth_control_warmth")
        auto_warmth:scheduleMidnightUpdate()
    else
        Options.setAutowarmthMode(auto_warmth.activate)
        auto_warmth:onAutoWarmthMode(AUTOWARMTH_OFF)
    end
end

function Light.setAuto(id, enabled, ui)
    local system = getSystem()
    if system then
        if id == "brightness" then
            system.hw_set_frontlight_auto_enabled(enabled and 1 or 0)
        else
            if enabled then yieldAutowarmth(ui) end
            system.hw_set_frontlight_color_auto_enabled(enabled and 1 or 0)
        end
        return
    end
    local auto_warmth = id == "warmth" and autowarmth(ui)
    if not auto_warmth then return end
    if enabled then
        auto_warmth.control_warmth = true
        G_reader_settings:makeTrue("autowarmth_control_warmth")
        if auto_warmth.activate == AUTOWARMTH_OFF then
            -- The mode it was last turned off from, as it doesn't keep one of its own
            auto_warmth:onAutoWarmthMode(Options.autowarmthMode())
        else
            auto_warmth:scheduleMidnightUpdate()
        end
    else
        yieldAutowarmth(ui)
    end
end

return Light
