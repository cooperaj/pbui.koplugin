-- Dictionary mode, from the menu's Dictionary button: its message once, with "don't show
-- again"; a tap on a word looks it up; a tap on the page closes the panel but stays in the
-- mode; long presses do nothing; the pin keeps the panel through taps on other words and
-- page turns; unpinned, a page turn closes it; the exit icon leaves the mode. The emulator
-- has no dictionaries, so KOReader's lookup is given a result.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local DictMode = require("pbui/dict/dictmode")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    G_reader_settings:delSetting("pbui_dict_mode_notice")

    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    local looked_up = {}
    local own_lookup = ui.dictionary.onLookupWord
    ui.dictionary.onLookupWord = function(dict, word, _is_sane, boxes)
        table.insert(looked_up, word)
        dict:showDict(word, {
            {
                dict = "Test Dictionary",
                word = word,
                definition = "A definition of " .. word .. ".",
            },
        }, boxes)
    end

    -- The menu's Dictionary button
    d.tap(632, 840)
    d.wait(1)
    local menu = top()
    d.check(
        menu.name == "pbui_menu" or menu.bottom_buttons ~= nil,
        "the menu: " .. tostring(menu.name)
    )
    local dict_button
    for _index, b in ipairs(menu.bottom_buttons) do
        if b.id == "dictionary" then dict_button = b end
    end
    d.tap(dict_button.cell.x + dict_button.cell.w / 2, dict_button.cell.y + dict_button.cell.h / 2)
    d.wait(1)
    d.check(DictMode.state(d.reader()) ~= nil, "dictionary mode on")
    local notice = top()
    d.check(notice.name == "pbui_dict_notice", "its message: " .. tostring(notice.name))
    d.shot("dictmode-notice")
    -- Don't show again, then close it with a tap outside
    local r = notice.check_rel
    d.tap(notice.dialog.x + r.x + 20, notice.dialog.y + r.y + r.h / 2)
    d.wait(0.5)
    d.check(notice.checked, "don't show again ticked")
    d.tap(30, 30)
    d.wait(0.5)
    d.check(
        top() ~= notice and G_reader_settings:isFalse("pbui_dict_mode_notice"),
        "closed, not to show again"
    )

    -- A tap on a word looks it up. KOReader times a long press (and shows its icon when
    -- it's reached) only when its highlight action isn't "ask"
    local GestureDetector = require("device/gesturedetector")
    local own_action = G_reader_settings:readSetting("default_highlight_action")
    G_reader_settings:saveSetting("default_highlight_action", "highlight")
    -- The selection's handles, painted with the hold, are painted over when the panel
    -- takes the word: what's set dirty from the panel's showing on must cover them
    local Selection = require("pbui/notes/selection")
    local own_show, own_dirty = ui.dictionary.onLookupWord, UIManager.setDirty
    local handles, covered
    ui.dictionary.onLookupWord = function(...)
        handles = Selection.marksRegion(ui.highlight)
        UIManager.setDirty = function(um, w, refresh, ...)
            local area = type(refresh) == "function" and select(2, refresh())
            if handles and area and area.contains and area:contains(handles) then covered = true end
            return own_dirty(um, w, refresh, ...)
        end
        return own_show(...)
    end
    d.tap(400, 700)
    d.wait(1)
    UIManager.setDirty, ui.dictionary.onLookupWord = own_dirty, own_show
    local p = top()
    d.check(
        p.name == "pbui_dict_panel" and #looked_up == 1,
        "a tap looks the word up: " .. tostring(looked_up[1])
    )
    d.check(handles ~= nil and covered, "the handles painted over when the panel opens")
    -- However long after the tap, no long-press icon
    d.wait(GestureDetector.LONG_HOLD_INTERVAL_S)
    d.check(not ui.highlight.long_hold_reached, "no long-press icon after a tap")
    G_reader_settings:saveSetting("default_highlight_action", own_action)
    local function button(action)
        for _index, b in ipairs(p.buttons) do
            if b.action == action then return b end
        end
    end
    d.check(p.mode and button("pin") and button("exit").icon == "exit", "the mode's pin and exit")
    d.shot("dictmode-panel")

    -- A tap on the page closes it, still in the mode
    d.tap(600, 300)
    d.wait(0.5)
    d.check(
        top() ~= p and DictMode.state(d.reader()) ~= nil,
        "closed by a tap on the page, still in the mode"
    )
    -- A long press does nothing
    d.hold(400, 700)
    d.wait(0.5)
    d.check(top() == d.reader() and #looked_up == 1, "a long press does nothing")
    d.check(ui.highlight.selected_text == nil, "and selects nothing")

    -- Pinned: another word replaces it, and a page turn keeps it
    d.tap(400, 700)
    d.wait(1)
    p = top()
    local pin = button("pin")
    d.tap(pin.rect.x + pin.rect.w / 2, pin.rect.y + pin.rect.h / 2)
    d.wait(0.5)
    d.check(p.pinned and button("pin").icon == "dic_sticked_ok", "pinned")
    d.shot("dictmode-pinned")
    local first = p.word
    d.tap(400, 300)
    d.wait(1)
    local p2 = top()
    d.check(
        p2.name == "pbui_dict_panel" and p2 ~= p and p2.pinned and #looked_up == 3,
        "another word, still pinned: " .. tostring(looked_up[3])
    )
    d.check(p2.word ~= first, "a different word: " .. p2.word)
    p = p2
    local page = d.reader():getCurrentPage()
    d.swipe(1000, 600, 200, 600)
    d.wait(1)
    d.check(d.reader():getCurrentPage() ~= page, "the page turned")
    d.check(
        top() == p and p.boxes == nil,
        "the pinned panel stays, without the old word's underline"
    )

    -- Unpinned, a page turn closes it
    pin = button("pin")
    d.tap(pin.rect.x + pin.rect.w / 2, pin.rect.y + pin.rect.h / 2)
    d.wait(0.5)
    d.check(not p.pinned, "unpinned")
    page = d.reader():getCurrentPage()
    d.swipe(1000, 600, 200, 600)
    d.wait(1)
    d.check(d.reader():getCurrentPage() ~= page and top() ~= p, "a page turn closes it")

    -- A word in the lower half: the panel at the top, pinned or not
    d.tap(400, 1300)
    d.wait(1)
    p = top()
    d.check(
        p.name == "pbui_dict_panel" and p.at_top and p.panel.y == 0,
        "a low word: the panel at the top"
    )
    d.shot("dictmode-top")
    pin = button("pin")
    d.tap(pin.rect.x + pin.rect.w / 2, pin.rect.y + pin.rect.h / 2)
    d.wait(0.5)
    d.tap(400, 700)
    d.wait(1)
    p = top()
    d.check(p.pinned and not p.at_top, "pinned, a word higher up: at the bottom")
    -- A low word still in sight above it ("thee.")
    d.tap(210, 970)
    d.wait(1)
    p = top()
    d.check(p.pinned and p.at_top, "pinned, a low word: at the top")
    pin = button("pin")
    d.tap(pin.rect.x + pin.rect.w / 2, pin.rect.y + pin.rect.h / 2)
    d.wait(0.5)
    d.tap(600, 900)
    d.wait(0.5)

    -- Exit leaves the mode
    d.tap(400, 700)
    d.wait(1)
    p = top()
    local exit = button("exit")
    d.tap(exit.rect.x + exit.rect.w / 2, exit.rect.y + exit.rect.h / 2)
    d.wait(0.8)
    d.check(DictMode.state(d.reader()) == nil and top() ~= p, "exit leaves the mode")
    -- The middle opens the menu again
    d.tap(632, 840)
    d.wait(1)
    d.check(top().bottom_buttons ~= nil, "a tap in the middle opens the menu again")
    top():onClose()
    d.wait(0.5)

    -- The message isn't shown again
    DictMode.enter(d.reader())
    d.wait(0.5)
    d.check(top() == d.reader(), "no message the second time")
    d.check(DictMode.state(d.reader()) ~= nil, "dictionary mode on again")

    -- One reading mode at a time: note mode leaves dictionary mode
    local NoteMode = require("pbui/notes/notemode")
    NoteMode.enter(d.reader(), { quiet = true })
    d.wait(0.5)
    d.check(
        NoteMode.state(d.reader()) ~= nil and DictMode.state(d.reader()) == nil,
        "entering note mode leaves dictionary mode"
    )
    -- ... and dictionary mode leaves note mode
    DictMode.enter(d.reader())
    d.wait(0.5)
    d.check(
        DictMode.state(d.reader()) ~= nil and NoteMode.state(d.reader()) == nil,
        "entering dictionary mode leaves note mode"
    )
    DictMode.exit(d.reader())
    d.check(d.reader().pbui.state.mode == nil, "no mode left")

    ui.dictionary.onLookupWord = own_lookup
    G_reader_settings:delSetting("pbui_dict_mode_notice")
end
