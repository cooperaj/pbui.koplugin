-- The firmware's standard messages (pbmessage.lua). The question: placed as the capture
-- `eraser-dialog-comment` (box 91-1172 across, 1031-1548 down, at 1264x1680), a tap beside
-- it does nothing, NO and YES each close it and call theirs. The info message: dp(465)
-- wide, its bottom dp(80) up, lower than the question, closes at a tap or after its timeout.
return function(d)
    local UIManager = require("ui/uimanager")
    local PbMessage = require("pbui/pbmessage")

    local ui = d.reader()
    d.wait(0.5)
    -- The firmware's full experience: nothing skipped
    G_reader_settings:saveSetting("pbui_streamline", false)
    local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
    local function center(r) return r.x + r.w / 2, r.y + r.h / 2 end
    local function near(a, b) return math.abs(a - b) <= 4 end

    local said
    local function ask(text)
        said = nil
        return PbMessage.question{
            text = text,
            on_yes = function() said = "yes" end,
            on_no = function() said = "no" end,
        }
    end

    local q = ask('This note contains the comment "yes" Delete comment?')
    d.wait(1)
    local b = q.dialog
    d.check(top() == q, "the question shown")
    d.check(near(b.x, 91) and near(b.x + b.w - 1, 1172) and near(b.y, 1031) and near(b.y + b.h - 1, 1548),
        string.format("placed as the capture: %d-%d, %d-%d", b.x, b.x + b.w, b.y, b.y + b.h))
    local icon = q:abs(q.icon_rel)
    d.check(near(icon.x, 154) and near(icon.y, 1132) and near(icon.w, 187),
        string.format("the icon %d wide at %d, %d", icon.w, icon.x, icon.y))
    local text = q:abs(q.text_rel)
    d.check(near(text.x, 451) and math.abs(text.y + text.h / 2 - (icon.y + icon.h / 2)) <= 1,
        string.format("the text at %d, centred on the icon", text.x))
    local no = q:abs(q.cells[1].rel)
    d.check(near(no.y - 1, 1420) and near(no.y + no.h, 1540) and near(q.dialog.x + q.mid_x, 632),
        string.format("the buttons %d-%d, the line between at %d", no.y, no.y + no.h, q.dialog.x + q.mid_x))
    d.shot("pbmessage-question")
    d.tap(600, 400)
    d.wait(0.5)
    d.check(top() == q and said == nil, "a tap beside it does nothing")
    d.tap(center(q:abs(q.cells[1].rel)))
    d.wait(1)
    d.check(top() ~= q and said == "no", "NO: closed, on_no")

    q = ask("Delete comments: 2?")
    d.wait(1)
    d.tap(center(q:abs(q.cells[2].rel)))
    d.wait(1)
    d.check(top() ~= q and said == "yes", "YES: closed, on_yes")

    -- A long text with no spaces still wraps, inside the box
    q = ask('This note contains the comment "' .. string.rep("a", 50) .. '..." Delete comment?')
    d.wait(1)
    text = q:abs(q.text_rel)
    d.check(text.x + text.w <= q.dialog.x + q.dialog.w - 60 and text.y > q.dialog.y, "a long word wraps inside")
    d.shot("pbmessage-question-long")
    q:onCancel()
    d.wait(0.5)

    -- The shared controls' confirmation: CANCEL | OK, its bottom dp(55.46) up, as high as
    -- its row and the footer
    local c = PbMessage.confirm{
        text = "Are you sure you want to delete the note?",
        on_ok = function() said = "ok" end,
        on_cancel = function() said = "cancel" end,
    }
    d.wait(1)
    b = c.dialog
    d.check(top() == c and near(b.w, 1088) and near(b.y + b.h, 1680 - 121), string.format("the confirmation: %d wide, bottom %d", b.w, b.y + b.h))
    local inner = 2 * 9 + 2 * 70 + 187 + 1 + 122
    d.check(near(b.h, inner), string.format("%d high (%d)", b.h, inner))
    d.check(c.cells[1].label == "Cancel" and c.cells[2].label == "OK", "CANCEL | OK")
    d.shot("pbmessage-confirm")
    said = nil
    d.tap(center(c:abs(c.cells[2].rel)))
    d.wait(1)
    d.check(top() ~= c and said == "ok", "OK: closed, on_ok")
    c = PbMessage.confirm{ text = "x", ok_text = "Delete", on_cancel = function() said = "cancel" end }
    d.wait(0.5)
    d.check(c.cells[2].label == "Delete", "its own OK text")
    c:onCancel()
    d.wait(0.5)
    d.check(top() ~= c and said == "cancel", "Back: closed, on_cancel")

    -- The native notice: placed as the capture `snapmsg` (box 91-1172 across, 1160-1548
    -- down, the icon at 154,1261), no buttons
    local nt = PbMessage.notice{ text = "Snapshot of the selected area is saved.", timeout = 30 }
    d.wait(1)
    b = nt.dialog
    local ni = nt:abs(nt.icon_rel)
    d.check(near(b.x, 91) and near(b.x + b.w - 1, 1172) and near(b.y, 1160) and near(b.y + b.h - 1, 1548),
        string.format("the notice placed as the capture: %d-%d, %d-%d", b.x, b.x + b.w, b.y, b.y + b.h))
    d.check(near(ni.x, 154) and near(ni.y, 1261) and nt.icon == "icon_information" and nt.cells == nil,
        string.format("its icon at %d,%d, no buttons", ni.x, ni.y))
    d.shot("pbmessage-notice")
    d.tap(600, 400)
    d.wait(0.5)
    d.check(top() ~= nt, "the notice closed at a tap")

    -- The info message
    local m = PbMessage.info{ text = "Translation for word has been saved to your Notes", icon = "done", timeout = 2 }
    d.wait(0.5)
    b = m.dialog
    d.check(top() == m and m.icon == "icon_done", "the info message shown, with the done icon")
    d.check(near(b.w, 1011) and near(b.y + b.h, 1680 - 174) and b.h < 518,
        string.format("%d wide, its bottom at %d, %d high", b.w, b.y + b.h, b.h))
    d.shot("pbmessage-info")
    d.wait(2)
    d.check(top() ~= m, "closed after its timeout")
    -- A bold word among the text
    m = PbMessage.info{ parts = { { text = "Translation for " }, { text = "Verona", bold = true },
        { text = " has been saved to your Notes" } }, icon = "done", timeout = 30 }
    d.wait(0.5)
    local words = m.textbox.words
    local bold_word
    for _, w in ipairs(words) do if w.text == "Verona" then bold_word = w end end
    d.check(bold_word and bold_word.face ~= words[1].face and words[2].text == "for", "the word bold among the rest")
    d.check(bold_word.x > words[2].x + 10, "a space before it")
    d.shot("pbmessage-info-bold")
    m:onClose()
    d.wait(0.5)
    m = PbMessage.info{ text = "Tap to close", timeout = 30 }
    d.wait(0.5)
    d.check(m.icon == "icon_information", "the information icon by default")
    d.tap(600, 400)
    d.wait(0.5)
    d.check(top() ~= m, "closed at a tap")
    -- Streamline interactions: a skippable question goes straight to its YES, a skippable
    -- message isn't shown; one not skippable still asks
    G_reader_settings:delSetting("pbui_streamline")
    local n = #UIManager._window_stack
    said = nil
    local skipped = PbMessage.question{ text = "x", skippable = true, on_yes = function() said = "yes" end }
    d.check(skipped == nil and said == "yes" and #UIManager._window_stack == n, "streamlined (the default): a skippable question says YES itself")
    skipped = PbMessage.confirm{ text = "x", skippable = true, on_ok = function() said = "ok" end }
    d.check(skipped == nil and said == "ok", "and a skippable confirmation OK")
    d.check(PbMessage.info{ text = "x", skippable = true } == nil and #UIManager._window_stack == n, "a skippable message not shown")
    q = ask("Not skippable")
    d.wait(0.5)
    d.check(top() == q, "a question that isn't skippable still asks")
    q:onCancel()
    d.wait(0.5)

    -- Its switch: pbui's item in KOReader's Settings tab, with its help
    local items = {}
    ui.pbui:addToMainMenu(items)
    local item = items.pbui and items.pbui.sub_item_table[1]
    d.check(items.pbui.sorting_hint == "tools" and item and item.checked_func() == true,
        "PocketBook UI > Streamline interactions, on")
    -- A tap: the firmware's dialog, what it does, DISABLE | ENABLE; the row redrawn
    local redrawn = 0
    local touchmenu = { updateItems = function() redrawn = redrawn + 1 end }
    local function choose(i)
        item.callback(touchmenu)
        d.wait(1)
        local dlg = top()
        d.check(dlg.name == "pbui_common_dialog" and dlg.title == item.text
            and dlg.buttons[1] == "Disable" and dlg.buttons[2] == "Enable", "a tap: its dialog, DISABLE | ENABLE")
        if i then
            local r = dlg:abs(dlg.cells[i].rel)
            d.tap(r.x + r.w / 2, r.y + r.h / 2)
        else
            dlg:onClose()
        end
        d.wait(1)
        d.check(top() ~= dlg, "closed")
    end
    choose(1)
    d.check(item.checked_func() == false and G_reader_settings:isFalse("pbui_streamline") and redrawn == 1, "DISABLE: off, the row redrawn")
    choose(nil)
    d.check(item.checked_func() == false, "× leaves it")
    choose(2)
    d.check(item.checked_func() == true and redrawn == 2, "ENABLE: on")
    G_reader_settings:delSetting("pbui_streamline")
    UIManager:setDirty(ui, "ui")
end
