--[[--
The frontlight's Auto settings, as the system panel's Auto boxes show them: the firmware's own
flags, through libinkview's hw_*frontlight*auto* functions (6.10).
Detail: SilverBullet Projects/pbui/Device integration (Light and fonts)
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
