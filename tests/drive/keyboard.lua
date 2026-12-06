-- The keyboard drawn like the firmware's: its sizes, white keys with grey borders, Enter
-- black, a tap typing as before (and the key outlined while pressed), shift, the symbols
-- labelled ?123 and ABC, and night mode.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Theme = require("pbui/base/theme")
    local Screen = require("device").screen
    local Search = require("pbui/reader/search")
    local ui = d.reader()
    local function find(name)
        for _index, w in ipairs(UIManager._window_stack) do
            if w.widget.name == name then return w.widget end
        end
    end
    local function grey(x, y)
        return Screen.bb:getPixel(x, y):getColor8().a
    end

    Search.showBar(ui, "")
    d.wait(1)
    local bar = find("pbui_search_bar")
    local kb = bar.input.keyboard
    d.check(kb and kb.pbui_styled, "the keyboard styled")
    d.shot("keyboard")

    local function keyBy(label)
        for _index, row in ipairs(kb.layout) do
            for _index, key in ipairs(row) do
                if key.label == label then return key end
            end
        end
    end
    -- Sizes: the firmware's keys, dp(8.28) apart
    local q = keyBy("q")
    local w = keyBy("w")
    d.check(
        math.abs(q.width - Theme.dp(48.7)) <= 2 and q.height == Theme.dp(55.6),
        "a key's size: " .. q.width .. " x " .. q.height
    )
    d.check(w[1].dimen.x - (q[1].dimen.x + q.width) == Theme.dp(8.3), "18 px between keys")
    d.check(q[1].dimen.x == Theme.dp(9.66), "21 px from the screen's edge: " .. q[1].dimen.x)
    -- The key white, its border grey; the keyboard's top a black line
    local f = q[1].dimen
    d.check(
        grey(f.x + 10, f.y + 5) == 255 and math.abs(grey(f.x + 10, f.y) - 0xA3) < 8,
        "a white key, a grey border"
    )
    d.check(grey(5, kb.dimen.y + 3) == 255, "white under the top line")
    local first = kb.layout[1][1][1].dimen.y - kb.dimen.y
    d.check(first == Theme.dp(9.66), "the keys 21 px below the top: " .. first)
    -- The search bar's bottom border on the keyboard's top line, × cell's too
    d.check(
        bar.bar.y + bar.bar.h - 1 == kb.dimen.y
            and grey(5, kb.dimen.y) == 0
            and grey(5, kb.dimen.y - 2) == 0
            and grey(5, kb.dimen.y - 3) == 255,
        "the bar's 3 px border ends on the keyboard's line: "
            .. bar.bar.y
            .. "+"
            .. bar.bar.h
            .. " "
            .. kb.dimen.y
    )
    local c = bar.close_rect
    d.check(
        grey(c.x + 5, c.y) == 0
            and grey(c.x + 5, c.y + 1) == 255
            and grey(c.x + 5, kb.dimen.y - 1) == 255,
        "×'s cell: 1 px lines at the box's outer edges"
    )
    -- Enter: black, "Search" in the search bar
    local enter = keyBy("⮠")
    d.check(grey(enter[1].dimen.x + 5, enter[1].dimen.y + 5) == 0, "Enter black")
    d.check(enter.pbui_look.text == "Search", "Enter reads Search")
    -- The firmware's English: four rows, nine letters on the second, centred
    d.check(
        #kb.layout == 4 and #kb.layout[1] == 10 and #kb.layout[2] == 9,
        "four rows, the second of nine"
    )
    local a = keyBy("a")
    d.check(math.abs(a[1].dimen.x - 83) <= 2, "the second row centred: " .. a[1].dimen.x)
    -- The symbols key and the space bar
    d.check(keyBy("⌥").pbui_look.text == "?123", "?123")
    d.check(keyBy("_").pbui_look.text == "English", "English on the space bar")

    -- A tap types, the key outlined while pressed, as the firmware's: its inside as it was,
    -- its edge black
    local inside_day = grey(f.x + 10, f.y + 10)
    q[1].inner_bordersize = 1
    UIManager:widgetRepaint(q[1], f.x, f.y)
    d.check(
        grey(f.x + 10, f.y + 10) == inside_day and grey(f.x + 2, f.y + f.h / 2) == 0,
        "pressed: outlined, not filled"
    )
    q[1].inner_bordersize = 0
    -- The refreshes a letter asks for: fast, as typing needs, not "ui" (PartialUpdate)
    local modes = {}
    local own_dirty = UIManager.setDirty
    local function count(m)
        if m then modes[m] = (modes[m] or 0) + 1 end
    end
    UIManager.setDirty = function(um, widget, mode, ...)
        if type(mode) == "function" then
            -- Counted when KOReader asks it, at the refresh
            local refresh = mode
            mode = function()
                local m, region, dither = refresh()
                count(m)
                return m, region, dither
            end
        else
            count(mode)
        end
        return own_dirty(um, widget, mode, ...)
    end
    d.tap(f.x + f.w / 2, f.y + f.h / 2)
    d.wait(0.5)
    UIManager.setDirty = own_dirty
    d.check(bar.input:getText() == "q", "q typed: " .. tostring(bar.input:getText()))
    d.check(
        (modes.fast or 0) > 0 and not modes.ui,
        "typing refreshed fast: fast " .. tostring(modes.fast) .. ", ui " .. tostring(modes.ui)
    )

    -- Pressed as the finger comes down, let go once it's lifted and the letter typed
    local function down(k)
        return (k[1].inner_bordersize or 0) > 0
    end
    d.touch(f.x + f.w / 2, f.y + f.h / 2)
    d.check(down(q), "pressed on touch, before the tap")
    d.tap(f.x + f.w / 2, f.y + f.h / 2)
    d.check(
        not down(q) and bar.input:getText() == "qq",
        "let go after the tap: " .. tostring(bar.input:getText())
    )
    -- A touch that never becomes a tap is let go
    d.touch(f.x + f.w / 2, f.y + f.h / 2)
    d.wait(3.2)
    d.check(not down(q) and bar.input:getText() == "qq", "a touch alone let go")
    bar.input:setText("q")

    -- Shift: capitals, the shift key shown on
    local shift = keyBy("\u{ED35}")
    d.tap(shift[1].dimen.x + 20, shift[1].dimen.y + 20)
    d.wait(0.5)
    d.check(
        keyBy("Q") ~= nil and not keyBy("\u{ED35}").pbui_look.black,
        "shift: capitals, its key as before"
    )
    d.shot("keyboard-shift")
    -- ?123, with shift on: the first symbols page all the same, ABC
    local function tapKey(label)
        local k = keyBy(label)
        d.tap(k[1].dimen.x + 20, k[1].dimen.y + 20)
        d.wait(0.5)
    end
    tapKey("⌥")
    d.check(
        keyBy("⌥").pbui_look.text == "ABC" and keyBy("1") and #kb.layout[2] == 10,
        "?123: the digits, ten on the second row"
    )
    d.check(keyBy("=\\<").pbui_look.icon == "keyboard_symbols_layer", "=\\< to the second page")
    d.shot("keyboard-symbols")
    -- =\< and back with ?123
    tapKey("=\\<")
    d.check(keyBy("π") and keyBy("℅") and keyBy("?123"), "the second page")
    d.shot("keyboard-symbols2")
    tapKey("π")
    d.check(
        bar.input:getText() == "qπ",
        "π typed, still on the page: " .. tostring(bar.input:getText())
    )
    d.check(keyBy("π") ~= nil, "the page kept")
    tapKey("?123")
    d.check(keyBy("1") ~= nil, "?123 back to the first page")
    -- ABC: the letters, lower case
    tapKey("=\\<")
    tapKey("⌥")
    d.check(keyBy("q") ~= nil and not kb.shiftmode, "ABC: lower case letters")

    -- Shift tapped twice: caps lock, kept after a letter, off with a tap on its key
    local function tapNow(label)
        local k = keyBy(label)
        d.tap(k[1].dimen.x + 20, k[1].dimen.y + 20)
        d.wait(0.1)
    end
    tapNow("\u{ED35}")
    tapNow("\u{ED35}")
    d.check(
        keyBy("\u{ED31}") and keyBy("\u{ED31}").pbui_look.icon == "keyboard_caps_lock",
        "shift twice: caps lock"
    )
    d.shot("keyboard-caps")
    tapKey("W")
    d.check(
        keyBy("Q") ~= nil and bar.input:getText() == "qπW",
        "caps lock kept after a letter: " .. tostring(bar.input:getText())
    )
    tapKey("\u{ED31}")
    d.check(keyBy("q") ~= nil and not kb.shiftmode, "caps lock off")
    -- Taps far apart: on, then off
    tapKey("\u{ED35}")
    kb.pbui_shift_tapped = kb.pbui_shift_tapped - require("ui/time").s(2)
    tapKey("\u{ED35}")
    d.check(keyBy("q") ~= nil and not kb.shiftmode, "shift tapped again later: off")

    -- Night mode: the keys dark, their labels light
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    UIManager:setDirty("all", "full")
    d.wait(0.5)
    q = keyBy("q") or keyBy("Q")
    f = q[1].dimen
    d.check(
        Screen.bb:getInverse() == 1 and 255 - grey(f.x + 10, f.y + 5) == 0,
        "night mode: the key dark"
    )
    d.shot("keyboard-night")
    -- Pressed in night mode: outlined, as the firmware's, not filled
    local inside, edge = grey(f.x + 10, f.y + 10), grey(f.x, f.y + f.h / 2)
    q:invert(true)
    d.wait(0.3)
    d.check(
        grey(f.x + 10, f.y + 10) == inside
            and grey(f.x, f.y + f.h / 2) ~= edge
            and grey(f.x + 2, f.y + f.h / 2) == grey(f.x, f.y + f.h / 2),
        "night mode: a pressed key outlined, not filled"
    )
    d.shot("keyboard-night-pressed")
    q:invert(false)
    d.wait(0.3)
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)

    bar:onClose()
    d.wait(0.5)
end
