-- Dates in the stock reader's formats, with day and month names filled in.
return function(d)
    local Dates = require("pbui/base/dates")
    local Utf8Proc = require("ffi/utf8proc")
    local t = os.time { year = 2026, month = 12, day = 5, hour = 9, min = 7 }

    d.check(Dates.format("%A %B %e, %H:%M", t) == "Saturday December 5, 09:07", "the panel's date")
    d.check(Dates.format("%a %H:%M", t) == "Sat 09:07", "the status bar's clock")
    d.check(Dates.format("%d.%M", t) == "05.07", "padded day")
    d.check(Dates.format("%B %d, %Y, %H:%M", t) == "December 05, 2026, 09:07", "a note's date")
    d.check(Dates.format("%b %p", t) == "%b %p", "other codes left as they are")
    d.check(Dates.format("%e %B %A, %H:%M", t) == "5 December Saturday, 09:07", "another order")
    -- The panel's header is in capitals in every language: past ASCII too
    d.check(Utf8Proc.uppercase_dumb("März") == "MÄRZ", "capitals past ASCII")
end
