--[[--
Swaps the page-turn buttons while reading goes right to left, as the stock reader's do when
the system language is Arabic. KOReader mirrors its taps and swipes then (ReaderView's
getTapZones: an RTL UI, or a book's inverted reading order, but not both) and leaves the
buttons alone, so the left button went back while a tap on the left went forward. Here the
buttons follow the taps, through KOReader's own Device:invertButtons. The user's "Invert page
turn buttons" setting still swaps them on top of this.
]]

local BD = require("ui/bidi")
local Device = require("device")
local Patch = require("pbui/base/patch")

local PageTurnKeys = {
    -- Whether the buttons are swapped by this module: the key map is the device's, not the
    -- book's, so it outlives a reader
    swapped = false,
}

-- Mirrored reading, as ReaderView:getTapZones has it
local function mirrored(ui)
    return (ui.view and ui.view.inverse_reading_order or false) ~= BD.mirroredUILayout()
end

local function set(swap)
    if swap == PageTurnKeys.swapped or not Device:hasKeys() then return end
    Device:invertButtons()
    PageTurnKeys.swapped = swap
end

--- The buttons as the reader's taps, now and when its reading order is toggled
function PageTurnKeys.install(ui)
    set(mirrored(ui))
    if not ui.view then return end
    Patch.wrap(ui.view, "onToggleReadingOrder", function(original, view, ...)
        local handled = original(view, ...)
        set(mirrored(ui))
        return handled
    end)
end

--- KOReader's own buttons back, for the file manager and the next book
function PageTurnKeys.restore()
    set(false)
end

return PageTurnKeys
