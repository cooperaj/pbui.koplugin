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

local Options = require("pbui/base/options")
local ReadingMode = require("pbui/base/readingmode")

local DictNotice = require("pbui/dict/dictnotice")

local DictMode = {}

--- The mode's state, while it's on: { pinned = bool, panel = the panel open }
function DictMode.state(ui)
    return ReadingMode.valueOf(ui, "dict")
end

function DictMode.enter(ui)
    if DictMode.state(ui) then return end
    ReadingMode.start(ui, "dict", { pinned = false }, DictMode.exit)
    if Options.dictModeNotice() and not ui.pbui.state.dict_notice_shown then
        ui.pbui.state.dict_notice_shown = true
        DictNotice:new({
            on_close = function(dont_show)
                if dont_show then Options.setDictModeNotice(false) end
            end,
        }):show()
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
local function lookupAt(ui, ges)
    local state = DictMode.state(ui)
    if state and state.panel then
        -- The pinned panel gives way to the new word's
        state.panel:onClose()
    end
    local highlight = ui.highlight
    if not highlight then return false end
    local held = highlight:onHold(nil, ges)
    -- The hold starts KOReader's long-press timer, which would show its long-press icon a
    -- moment later: the mode's taps have no long press, and no release reaches KOReader to
    -- stop it
    highlight:_resetHoldTimer(true)
    if not held or not (highlight.selected_text and highlight.is_word_selection) then
        highlight:clear()
        return false
    end
    highlight:lookupDictWord()
    return true
end

--- A tap on the page while the mode is on (the plugin's tap zone)
function DictMode.onTap(ui, ges)
    local m = DictMode.state(ui)
    if not m then return false end
    lookupAt(ui, ges)
    return true
end

--- A tap on the page beside the open panel: a pinned panel looks up the word tapped,
--- otherwise the panel closes
function DictMode.onPageTap(ui, ges)
    local state = DictMode.state(ui)
    if state and state.pinned then
        lookupAt(ui, ges)
    elseif state and state.panel then
        state.panel:onClose()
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
    local state = DictMode.state(ui)
    if not (state and state.panel) then return end
    if state.pinned then
        state.panel:forgetWord()
    else
        state.panel:onClose()
    end
end

--- The panel's pin and exit
function DictMode.onAction(ui, action, panel)
    local state = DictMode.state(ui)
    if not state then return end
    if action == "pin" then
        state.pinned = not state.pinned
        panel:setPinned(state.pinned)
    elseif action == "exit" then
        DictMode.exit(ui)
    end
end

return DictMode
