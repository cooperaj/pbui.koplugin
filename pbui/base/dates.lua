--[[--
Dates as the stock reader writes them: in its formats, strftime codes as the firmware's
TimeFormat* strings have them (translated, so each language has its own order), with day
and month names from pbui's catalog, or else KOReader's.

Only the codes the formats use: %A %a %B %e %d %Y %H %M. Short month names (%b) are left
out: the firmware's are unreliable (Arabic "Dec" is "decimal system").
]]

local _ = require("pbui/base/l10n")

local Dates = {}

-- In os.date's wday order. Translated as the module loads, after main.lua has loaded
-- pbui's catalog; KOReader restarts when its language changes
local DAYS = {
    _("Sunday"),
    _("Monday"),
    _("Tuesday"),
    _("Wednesday"),
    _("Thursday"),
    _("Friday"),
    _("Saturday"),
}
local SHORT_DAYS = { _("Sun"), _("Mon"), _("Tue"), _("Wed"), _("Thu"), _("Fri"), _("Sat") }
local MONTHS = {
    _("January"),
    _("February"),
    _("March"),
    _("April"),
    _("May"),
    _("June"),
    _("July"),
    _("August"),
    _("September"),
    _("October"),
    _("November"),
    _("December"),
}

--- format with the codes above filled in for time (os.time(); now by default). Other
-- codes are left as they are.
function Dates.format(format, time)
    local t = os.date("*t", time)
    local values = {
        A = DAYS[t.wday],
        a = SHORT_DAYS[t.wday],
        B = MONTHS[t.month],
        e = tostring(t.day),
        d = ("%02d"):format(t.day),
        Y = tostring(t.year),
        H = ("%02d"):format(t.hour),
        M = ("%02d"):format(t.min),
    }
    return (format:gsub("%%(%a)", values))
end

return Dates
