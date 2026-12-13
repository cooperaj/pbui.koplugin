-- The firmware's standard messages (pbmessage.lua): question, notice and info message
return function(d)
    local UIManager = require("ui/uimanager")
    local PbMessage = require("pbui/widgets/pbmessage")

    d.wait(0.5)
    -- The firmware's full experience: nothing skipped
    G_reader_settings:saveSetting("pbui_streamline", false)
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function near(a, b)
        return math.abs(a - b) <= 4
    end

    local said
    local function ask(text)
        said = nil
        return PbMessage.question {
            text = text,
            on_yes = function()
                said = "yes"
            end,
            on_no = function()
                said = "no"
            end,
        }
    end

    local q = ask('This note contains the comment "yes" Delete comment?')
    d.wait(1)
    local b = q.dialog
    -- Dialog.qml's box, icon, text and buttons, at the captures' size (1264x1680)
    local dp = require("pbui/base/theme").dp
    local screen_w, screen_h = 1264, 1680
    d.check(top() == q, "the question shown")
    d.check(
        near(b.w, dp(500))
            and near(b.h, dp(200))
            and near(b.x, (screen_w - dp(500)) / 2)
            and near(b.y + b.h, screen_h - dp(80)),
        string.format("placed as Dialog.qml: %d-%d, %d-%d", b.x, b.x + b.w, b.y, b.y + b.h)
    )
    local icon = q:abs(q.icon_rel)
    d.check(
        near(icon.x, b.x + dp(20)) and near(icon.y, b.y + dp(30)),
        string.format("the icon at %d, %d", icon.x, icon.y)
    )
    local text = q:abs(q.text_rel)
    d.check(
        near(text.x, icon.x + icon.w + dp(30))
            and near(text.x + text.w, b.x + b.w - dp(30))
            and math.abs(text.y + text.h / 2 - (icon.y + icon.h / 2)) <= 1,
        string.format("the text at %d, centred on the icon", text.x)
    )
    local no = q:abs(q.cells[1].rel)
    d.check(
        near(no.y + no.h, b.y + b.h - dp(4.32) / 2)
            and near(no.h, dp(56))
            and near(q.dialog.x + q.mid_x, b.x + b.w / 2),
        string.format(
            "the buttons %d-%d, the line between at %d",
            no.y,
            no.y + no.h,
            q.dialog.x + q.mid_x
        )
    )
    d.shot("pbmessage-question")

    -- A pressed button inverts inside the frame only: the frame stays black around it,
    -- its inner half (the buttons reach half the border in) and its rounded inner corner too
    local Screen = require("device").screen
    local function dark(x, y)
        return Screen.bb:getPixel(math.floor(x), math.floor(y)):getColor8().a < 128
    end
    local function pressedFrame(dialog, i)
        dialog.pressed = i
        UIManager:setDirty(dialog, "ui")
        UIManager:forceRePaint()
        local box, cell = dialog.dialog, dialog:abs(dialog.cells[i].rel)
        local border = dialog.border
        local right, bottom = box.x + box.w, box.y + box.h
        local mid_y, mid_x = cell.y + cell.h / 2, cell.x + cell.w / 2
        local ok = dark(right - 1, mid_y)
            and dark(right - border + 1, mid_y)
            and dark(mid_x, bottom - 1)
            and dark(mid_x, bottom - border + 1)
            and dark(right - border - 1, bottom - border - 1)
            and dark(cell.x + 4, mid_y)
        dialog.pressed = nil
        UIManager:setDirty(dialog, "ui")
        UIManager:forceRePaint()
        return ok
    end
    d.check(pressedFrame(q, 2), "YES pressed: inverted, the frame left black around it")
    d.tap(600, 400)
    d.wait(0.5)
    d.check(top() == q and said == nil, "a tap beside it does nothing")
    d.button(q, 1)
    d.check(top() ~= q and said == "no", "NO: closed, on_no")

    q = ask("Delete comments: 2?")
    d.wait(1)
    d.button(q, 2)
    d.check(top() ~= q and said == "yes", "YES: closed, on_yes")

    -- A long text with no spaces still wraps, inside the box
    q = ask('This note contains the comment "' .. string.rep("a", 50) .. '..." Delete comment?')
    d.wait(1)
    text = q:abs(q.text_rel)
    d.check(
        text.x + text.w <= q.dialog.x + q.dialog.w - 60 and text.y > q.dialog.y,
        "a long word wraps inside"
    )
    d.shot("pbmessage-question-long")
    q:onCancel()
    d.wait(0.5)

    -- The shared controls' confirmation: CANCEL | OK, its bottom dp(55.46) up, as high as
    -- its row and the footer
    local c = PbMessage.confirm {
        text = "Are you sure you want to delete the note?",
        on_ok = function()
            said = "ok"
        end,
        on_cancel = function()
            said = "cancel"
        end,
    }
    d.wait(1)
    b = c.dialog
    d.check(
        top() == c and near(b.w, 1088) and near(b.y + b.h, 1680 - 121),
        string.format("the confirmation: %d wide, bottom %d", b.w, b.y + b.h)
    )
    local inner = 2 * 9 + 2 * 70 + 187 + 1 + 122
    d.check(near(b.h, inner), string.format("%d high (%d)", b.h, inner))
    d.check(c.cells[1].label == "Cancel" and c.cells[2].label == "OK", "CANCEL | OK")
    d.shot("pbmessage-confirm")
    d.check(pressedFrame(c, 1), "CANCEL pressed: the frame's corner left black")
    said = nil
    d.button(c, 2)
    d.check(top() ~= c and said == "ok", "OK: closed, on_ok")
    c = PbMessage.confirm {
        text = "x",
        ok_text = "Delete",
        on_cancel = function()
            said = "cancel"
        end,
    }
    d.wait(0.5)
    d.check(c.cells[2].label == "Delete", "its own OK text")
    c:onCancel()
    d.wait(0.5)
    d.check(top() ~= c and said == "cancel", "Back: closed, on_cancel")

    -- The native notice: placed as the capture `snapmsg` (box 91-1172 across, 1160-1548
    -- down, the icon at 154,1261), no buttons
    local nt = PbMessage.notice { text = "Snapshot of the selected area is saved.", timeout = 30 }
    d.wait(1)
    b = nt.dialog
    local ni = nt:abs(nt.icon_rel)
    d.check(
        near(b.x, 91)
            and near(b.x + b.w - 1, 1172)
            and near(b.y, 1160)
            and near(b.y + b.h - 1, 1548),
        string.format(
            "the notice placed as the capture: %d-%d, %d-%d",
            b.x,
            b.x + b.w,
            b.y,
            b.y + b.h
        )
    )
    d.check(
        near(ni.x, 154) and near(ni.y, 1261) and nt.icon == "icon_information" and nt.cells == nil,
        string.format("its icon at %d,%d, no buttons", ni.x, ni.y)
    )
    d.shot("pbmessage-notice")
    d.tap(600, 400)
    d.wait(0.5)
    d.check(top() ~= nt, "the notice closed at a tap")

    -- The info message
    local m = PbMessage.info {
        text = "Translation for word has been saved to your Notes",
        icon = "done",
        timeout = 2,
    }
    d.wait(0.5)
    b = m.dialog
    d.check(top() == m and m.icon == "icon_done", "the info message shown, with the done icon")
    d.check(
        near(b.w, 1011) and near(b.y + b.h, 1680 - 174) and b.h < 518,
        string.format("%d wide, its bottom at %d, %d high", b.w, b.y + b.h, b.h)
    )
    d.shot("pbmessage-info")
    d.wait(2)
    d.check(top() ~= m, "closed after its timeout")
    -- A bold word among the text
    m = PbMessage.info {
        parts = {
            { text = "Translation for " },
            { text = "Verona", bold = true },
            { text = " has been saved to your Notes" },
        },
        icon = "done",
        timeout = 30,
    }
    d.wait(0.5)
    local words = m.textbox.words
    local bold_word
    for _index, w in ipairs(words) do
        if w.text == "Verona" then bold_word = w end
    end
    d.check(
        bold_word and bold_word.face ~= words[1].face and words[2].text == "for",
        "the word bold among the rest"
    )
    d.check(bold_word.x > words[2].x + 10, "a space before it")
    d.check(words[1].x < words[2].x, "English parts: the first word at the left")
    d.shot("pbmessage-info-bold")
    m:onClose()
    d.wait(0.5)
    -- Arabic parts read from the right: each line's first word right of its next
    m = PbMessage.info {
        parts = {
            { text = "هل تريد ضبط " },
            { text = "شعار بدء التشغيل", bold = true },
            { text = " في جهازك؟" },
        },
        timeout = 30,
    }
    d.wait(0.5)
    words = m.textbox.words
    d.check(
        words[1].y == words[2].y and words[1].x > words[2].x,
        "Arabic parts: the first word right of the second, on its line"
    )
    d.check(
        m.textbox:getSize().w == m.text_rel.w and words[1].x + words[1].w == m.text_rel.w,
        "Arabic parts: the line right-aligned"
    )
    d.shot("pbmessage-info-arabic")
    m:onClose()
    d.wait(0.5)
    m = PbMessage.info { text = "Tap to close", timeout = 30 }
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
    local skipped = PbMessage.question {
        text = "x",
        skippable = true,
        on_yes = function()
            said = "yes"
        end,
    }
    d.check(
        skipped == nil and said == "yes" and #UIManager._window_stack == n,
        "streamlined (the default): a skippable question says YES itself"
    )
    skipped = PbMessage.confirm {
        text = "x",
        skippable = true,
        on_ok = function()
            said = "ok"
        end,
    }
    d.check(skipped == nil and said == "ok", "and a skippable confirmation OK")
    d.check(
        PbMessage.info { text = "x", skippable = true } == nil and #UIManager._window_stack == n,
        "a skippable message not shown"
    )
    q = ask("Not skippable")
    d.wait(0.5)
    d.check(top() == q, "a question that isn't skippable still asks")
    q:onCancel()
    d.wait(0.5)
    G_reader_settings:delSetting("pbui_streamline")
end
