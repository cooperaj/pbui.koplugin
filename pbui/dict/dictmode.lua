--[[--
The firmware's dictionary mode, from the menu's Dictionary button: a tap on a word looks it up.
Reproduces DictionaryView.qml; `dictionary`.
Detail: SilverBullet Projects/pbui/Stock reader (Dictionary)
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
