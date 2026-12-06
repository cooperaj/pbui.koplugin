-- The Settings sheet: open it from the menu, change something on each tab, close it.
return function(d)
    local Options = require("pbui/base/options")
    local ui = d.reader()

    d.tap(632, 840)
    d.wait(1)
    d.tap(212, 1320) -- Settings
    d.wait(1)
    d.shot("sheet-page")

    -- Page: the widest margins, the narrowest line spacing, a size up, hyphenation off
    local margins_before = Options.margins(ui)
    d.tap(700, 1365)
    d.wait(1.5)
    d.check(Options.margins(ui) == "large", "margins large, were " .. tostring(margins_before))
    d.tap(316, 1365)
    d.wait(1.5)
    d.check(Options.lineSpacing(ui) == "small", "line spacing small")
    local pt = Options.fontPoints(ui)
    d.tap(946, 1588) -- +
    d.wait(1.5)
    d.check(Options.fontPoints(ui) == pt + 1, "font a point bigger")
    -- The slider: the size shows while it's dragged and changes when it's let go
    d.drag(296, 1588, 420, 1588)
    d.wait(0.5)
    d.check(Options.fontPoints(ui) == pt + 1, "size unchanged while dragging")
    d.shot("sheet-page-dragging")
    d.release(420, 1588)
    d.wait(1.5)
    local dragged = Options.fontPoints(ui)
    d.check(dragged > pt + 1, "size set by the slider: " .. dragged)
    d.tap(76, 1588) -- −
    d.wait(1.5)
    d.check(Options.fontPoints(ui) == dragged - 1, "font a point smaller")
    local hyph = Options.hyphenation(ui)
    d.tap(1150, 1365)
    d.wait(1.5)
    d.check(Options.hyphenation(ui) == not hyph, "hyphenation switched")
    d.shot("sheet-page-changed")

    -- Font: Bold, then the first font in the list
    d.tap(340, 1140)
    d.wait(1)
    d.shot("sheet-font")
    d.tap(1074, 1570) -- Bold
    d.wait(1.5)
    d.check(Options.weight(ui) == "bold", "bold")
    -- The list follows the finger, and a flick carries it on
    local tab = ui.pbui.sheet.tabs[2]
    local font = Options.font(ui)
    local start = tab.scroll.offset
    d.drag(400, 1250, 400, 1450)
    d.wait(0.5)
    d.check(
        tab.scroll.offset == math.max(0, start - 200),
        "dragged with the finger: " .. start .. " to " .. tab.scroll.offset
    )
    d.release(400, 1450)
    d.wait(0.5)
    local before = tab.scroll.offset
    d.swipe(400, 1300, 400, 1400)
    d.wait(1)
    d.check(
        tab.scroll.offset == math.max(0, before - 200),
        "flicked twice as far: " .. before .. " to " .. tab.scroll.offset
    )
    for _ = 1, 5 do
        d.swipe(400, 1250, 400, 1600)
        d.wait(0.5)
    end
    d.check(tab.scroll.offset == 0, "at the top")
    d.tap(400, 1250)
    d.wait(2)
    d.check(
        Options.font(ui) ~= font,
        "font changed from " .. tostring(font) .. " to " .. tostring(Options.font(ui))
    )
    d.shot("sheet-font-changed")

    -- Display: the pages left on and off again
    d.tap(492, 1140)
    d.wait(1)
    local left = Options.pagesLeft()
    d.tap(1120, 1480)
    d.wait(1.5)
    d.check(Options.pagesLeft() == not left, "pages left switched")
    d.shot("sheet-display")
    d.tap(1120, 1480)
    d.wait(1.5)
    d.check(Options.pagesLeft() == left, "pages left switched back")
    -- The fifth row, KOReader's status bar, is under the others
    d.drag(600, 1600, 600, 1300)
    d.release(600, 1300)
    d.wait(1)
    local display = ui.pbui.sheet.tabs[3]
    d.check(
        display.scroll.offset == display.scroll:max() and display.scroll:max() > 0,
        "scrolled to the last row"
    )
    d.shot("sheet-display-scrolled")

    -- A tap on the page closes it
    d.tap(632, 500)
    d.wait(1)
    d.check(
        Options.weight(ui) == "bold",
        "still bold: " .. tostring(ui.document.configurable.font_base_weight)
    )
    d.shot("sheet-closed")
end
