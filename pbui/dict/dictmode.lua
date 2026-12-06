--[[--
The firmware's dictionary mode (DictionaryView.qml), from the menu's Dictionary button:

- On entering it, the firmware's message (dictnotice.lua), once each time a book is opened,
  until "don't show again" is ticked. Nothing else shows until a word is tapped.
- A tap on a word looks it up (its tapInterceptor): the word is selected as KOReader's long
  press selects one, and looked up, into the dictionary panel, at the top for a word in the
  lower half and at the bottom otherwise (its isOnTop), pinned or not. A tap where there's
  no word does nothing.
- With the panel open, a tap on the page closes it, staying in the mode; pinned (the
  panel's pin, dic_sticked: the firmware's lock view), the panel stays and a tap on the
  page looks up the word tapped.
- Long presses do nothing (its holdInterceptor). Swipes still turn pages; a page turn
  closes the panel unless it's pinned.
- The panel's exit icon (exit, in place of ×) leaves the mode.

While the mode is on, the plugin's tap zone comes before all of KOReader's (links,
highlights, the menu, page turns), as the firmware's interceptor takes every tap.

The firmware also lays the page out above a pinned panel (dictionary_window_height). Left
out: in KOReader that means laying the whole book out again at each pin and unpin, too slow
for what it gives; the panel's moving to the top keeps the word in sight instead.
]]

local Event = require("ui/event")

local ReadingMode = require("pbui/base/readingmode")

local DictNotice = require("pbui/dict/dictnotice")

local DictMode = {}

local NOTICE_SETTING = "pbui_dict_mode_notice"

--- The mode's state, while it's on: { pinned = bool, panel = the panel open }
function DictMode.state(ui)
    return ReadingMode.active(ui, "dict")
end

function DictMode.enter(ui)
    if DictMode.state(ui) then return end
    ReadingMode.start(ui, "dict", { pinned = false }, DictMode.exit)
    if G_reader_settings:nilOrTrue(NOTICE_SETTING) and not ui.pbui.state.dict_notice_shown then
        ui.pbui.state.dict_notice_shown = true
        DictNotice
            :new({
                on_close = function(dont_show)
                    if dont_show then G_reader_settings:saveSetting(NOTICE_SETTING, false) end
                end,
            })
            :show()
    end
end

function DictMode.exit(ui)
    local m = DictMode.state(ui)
    if not m then return end
    ReadingMode.clear(ui, "dict")
    if m.panel then m.panel:onClose() end
end

--- Looks up the word at a tap, as a long press would select it. Returns true if there was
--- a word.
function DictMode.lookupAt(ui, ges)
    local m = DictMode.state(ui)
    if m and m.panel then
        -- The pinned panel gives way to the new word's
        m.panel:onClose()
    end
    local hl = ui.highlight
    if not hl then return false end
    local held = hl:onHold(nil, ges)
    -- The hold starts KOReader's long-press timer, which would show its long-press icon a
    -- moment later: the mode's taps have no long press, and no release reaches KOReader to
    -- stop it
    hl:_resetHoldTimer(true)
    if not held or not (hl.selected_text and hl.is_word_selection) then
        hl:clear()
        return false
    end
    hl:lookupDictWord()
    return true
end

--- A tap on the page while the mode is on (the plugin's tap zone)
function DictMode.onTap(ui, ges)
    local m = DictMode.state(ui)
    if not m then return false end
    DictMode.lookupAt(ui, ges)
    return true
end

--- A tap on the page beside the open panel: a pinned panel looks up the word tapped,
--- otherwise the panel closes
function DictMode.onPageTap(ui, ges)
    local m = DictMode.state(ui)
    if m and m.pinned then
        DictMode.lookupAt(ui, ges)
    elseif m and m.panel then
        m.panel:onClose()
    end
end

--- A swipe beside the open panel: a page turn, which closes it unless it's pinned
function DictMode.onPageGesture(ui, ges)
    local m = DictMode.state(ui)
    if m and m.panel and not m.pinned then m.panel:onClose() end
    ui:handleEvent(Event:new("Gesture", ges))
end

--- After a page turn: the panel closes unless it's pinned; pinned, its underline goes
function DictMode.onPageUpdate(ui)
    local m = DictMode.state(ui)
    if not (m and m.panel) then return end
    if m.pinned then
        m.panel:forgetWord()
    else
        m.panel:onClose()
    end
end

--- The panel's pin and exit
function DictMode.onAction(ui, action, panel)
    local m = DictMode.state(ui)
    if not m then return end
    if action == "pin" then
        m.pinned = not m.pinned
        panel:setPinned(m.pinned)
    elseif action == "exit" then
        DictMode.exit(ui)
    end
end

return DictMode
