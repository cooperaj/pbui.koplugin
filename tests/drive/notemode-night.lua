-- Note mode in night mode: the smaller page shows inverted like the rest, the strips beside
-- it dark rather than white, and marking a word works.
return function(d)
    local Device = require("device")
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local NoteMode = require("pbui/notes/notemode")
    local Screen = Device.screen
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    G_reader_settings:saveSetting("pbui_note_help", false)
    G_reader_settings:saveSetting("highlight_color", "yellow")
    d.reader().view.highlight.saved_color = "yellow"
    local was = G_reader_settings:isTrue("night_mode")
    if not was then
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        d.wait(0.5)
    end
    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local m = NoteMode.enter(d.reader())
    d.wait(1)
    d.shot("notemode-night")
    -- What shows is the buffer inverted
    local function shown(x, y)
        local v = Screen.bb:getPixel(x, y):getColor8().a
        if Screen.bb:getInverse() == 1 then v = 255 - v end
        return v
    end
    local p = m.page
    d.check(
        shown(math.floor(p.x / 2), 800) < 60,
        "the strip beside the page shows dark: " .. shown(math.floor(p.x / 2), 800)
    )
    d.check(
        shown(p.x + 20, p.y + p.h - 5) < 60,
        "the page's own margin shows dark: " .. shown(p.x + 20, p.y + p.h - 5)
    )
    local before = #ui.annotation.annotations
    d.tap(400, 700)
    d.wait(1)
    d.check(#ui.annotation.annotations == before + 1, "a word marked in night mode")
    -- Its colour as KOReader shows a highlight in night mode (a dim yellow), not inverted
    -- to blue: sampled in the mark, away from the letters, on the screen as it shows
    local hl = ui.highlight
    local boxes = require("pbui/notes/annotations").highlightBoxes(hl, #ui.annotation.annotations)
    local b = m:toScreen(boxes[1])
    local c = Screen.bb:getPixel(b.x + 2, b.y + 2):getColorRGB32()
    local r, g, bl = c.r, c.g, c.b
    if Screen.bb:getInverse() == 1 then
        r, g, bl = 255 - r, 255 - g, 255 - bl
    end
    d.check(r > bl and g > bl, string.format("the mark shows yellowish: %d,%d,%d", r, g, bl))
    d.shot("notemode-night-marked")
    -- Its menu in night mode: the page as it was behind it (the firmware's compact menu
    -- fades nothing), and as it was once it's gone
    local function sum()
        local t = 0
        for yy = 1150, 1220, 2 do
            for xx = 150, 800, 3 do
                t = t + shown(xx, yy)
            end
        end
        return t
    end
    local before_menu = sum()
    d.tap(400, 700)
    d.wait(1)
    local menu = UIManager._window_stack[#UIManager._window_stack].widget
    d.check(menu.name == "pbui_choice", "the mark's menu")
    d.shot("notemode-night-menu")
    local behind = sum()
    d.check(
        behind == before_menu,
        string.format("the page unfaded behind it: %d from %d", behind, before_menu)
    )
    menu:onCancel()
    d.wait(1)
    d.check(
        sum() == before_menu,
        string.format("as it was once it's gone: %d, %d", sum(), before_menu)
    )
    ui.highlight:deleteHighlight(#ui.annotation.annotations)
    NoteMode.exit(d.reader())
    d.wait(0.5)
    if not was then
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        d.wait(0.5)
    end
end
