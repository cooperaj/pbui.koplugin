-- The Settings sheet: open it from the menu, change something on each tab, close it.
return function(d)
    local Options = require("pbui/options")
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
    local start = tab.offset
    d.drag(400, 1250, 400, 1450)
    d.wait(0.5)
    d.check(tab.offset == math.max(0, start - 200), "dragged with the finger: " .. start .. " to " .. tab.offset)
    d.release(400, 1450)
    d.wait(0.5)
    local before = tab.offset
    d.swipe(400, 1300, 400, 1400)
    d.wait(1)
    d.check(tab.offset == math.max(0, before - 200), "flicked twice as far: " .. before .. " to " .. tab.offset)
    for _ = 1, 5 do
        d.swipe(400, 1250, 400, 1600)
        d.wait(0.5)
    end
    d.check(tab.offset == 0, "at the top")
    d.tap(400, 1250)
    d.wait(2)
    d.check(Options.font(ui) ~= font, "font changed from " .. tostring(font) .. " to " .. tostring(Options.font(ui)))
    d.shot("sheet-font-changed")

    -- Display, with KOReader's status bar showing one item at a time: the switches choose
    -- the one shown, and switching it off hides the bar
    local footer = ui.view.footer
    footer.settings.all_at_once = false
    footer.settings.page_progress = true
    footer.settings.pages_left = true
    footer:updateFooterTextGenerator()
    footer.mode = footer.mode_list.page_progress
    footer:applyFooterMode()
    footer:refreshFooter(true, true)
    d.wait(1)
    d.tap(492, 1140)
    d.wait(1)
    d.check(Options.footerItem(ui, "page_progress"), "pages shown")
    d.tap(1120, 1480) -- Pages left on
    d.wait(1.5)
    d.check(footer.mode == footer.mode_list.pages_left, "pages left shown")
    d.check(not Options.footerItem(ui, "page_progress"), "pages switched off with it")
    d.shot("sheet-display")
    d.tap(1120, 1480) -- and off
    d.wait(1.5)
    d.check(not ui.view.footer_visible, "status bar hidden, not moved on to another item")
    d.check(footer.settings.pages_left, "pages left kept in KOReader's list")
    d.tap(1120, 1245) -- Pages on
    d.wait(1.5)
    d.check(ui.view.footer_visible and footer.mode == footer.mode_list.page_progress, "pages shown again")

    -- All at once: each switch adds or removes its item
    footer.settings.all_at_once = true
    footer:updateFooterTextGenerator()
    d.check(Options.footerItem(ui, "page_progress") and Options.footerItem(ui, "pages_left"), "both shown")
    d.tap(1120, 1480) -- Pages left
    d.wait(1.5)
    d.check(Options.footerItem(ui, "page_progress") and not footer.settings.pages_left, "pages left removed")
    d.tap(1120, 1480)
    d.wait(1.5)
    d.check(Options.footerItem(ui, "page_progress") and Options.footerItem(ui, "pages_left"), "pages left back")
    footer.settings.all_at_once = false
    footer.settings.pages_left = true

    -- A tap on the page closes it
    d.tap(632, 500)
    d.wait(1)
    d.check(Options.weight(ui) == "bold", "still bold: " .. tostring(ui.document.configurable.font_base_weight))
    d.shot("sheet-closed")
end
