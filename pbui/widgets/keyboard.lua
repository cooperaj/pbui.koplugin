--[[--
KOReader's on-screen keyboard, drawn like the firmware's (the `stock-comment-view`
capture). The firmware draws its keyboard natively, not in QML, so sizes come from the
capture:

- The keyboard white, a black line along its top, the keys dp(9.66) below it and dp(9.2)
  above the bottom. The firmware's word suggestions strip, between the line and the
  keys, is left out: KOReader has no suggestions (`stock-keyboard-suggest`).
- Keys dp(48.7) x dp(55.6), dp(8.3) apart, dp(9.66) in from the screen's edges: white,
  a 1 px #A3A3A3 border, corners rounded dp(1.84).
- Letters in Roboto Bold, about 10 pt. Other labels ("?123") in the body size, regular.
- The space bar shows the layout's language in #555555 ("English").
- Shift, backspace, the globe and Enter are the theme's keyboard_* icons. Enter is a
  black key with the icon white (keyboard_return_in).
- A pressed key is black with its label white (the icons' _inv versions). Shift on for
  one letter changes only the letters; caps lock (shift tapped twice, or held) shows
  keyboard_caps_lock (`stock-keyboard-caps`).
- Enter takes a name from the box it's typing in, if it has one (pbui_enter_label): the
  search bar's is "Search", white on the black key, as the firmware's.
- KOReader's second symbol on a key (what a swipe up types) small at its top right, #555555.

English has the firmware's four rows and two symbol pages (keyboard_en.lua), in place of
KOReader's layout. Other languages keep KOReader's layouts (the number row, the arrows),
drawn the same way. KOReader still handles taps, swipes, holds and the accent popups.
Its SYM key (⌥) is labelled "?123" as the firmware's is, "ABC" on the symbols.

Hooks: VirtualKeyboard.addKeys sets the sizes before KOReader lays the keys out, then
takes over the keyboard frame's painting. VirtualKey.init gives each key's frame a paintTo
of its own. KOReader repaints a pressed key by painting that frame alone
(VirtualKey:update_keyboard), and marks it pressed with inner_bordersize, so the frame is
where the drawing has to go. That repaint, and InputText's after each edit, ask for "ui"
refreshes, made "fast" while this keyboard is up (see asFast).

Night mode: every fill goes through Draw.fill (see draw.lua). The keyboard covers a third
of the screen, and KOReader's own fills of that size take the slow per-pixel path when
the screen is inverted.

Only while a book is open: the plugin skins the reader, and the file manager keeps
KOReader's keyboard.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")
local logger = require("logger")
local time = require("ui/time")

local Draw = require("pbui/base/draw")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local Keyboard = {}

local BORDER = Blitbuffer.Color8(0xA3)
local SPACE_TEXT = Blitbuffer.Color8(0x55)

-- KOReader's labels for its special keys (the layouts' private-use glyphs)
local SHIFT, CAPS, BACKSPACE = "\u{ED35}", "\u{ED31}", "\u{E76D}"
local GLOBE, ENTER, SYM, SPACE = "🌐", "⮠", "⌥", "_"
-- The firmware's key to its second symbols page (keyboard_en.lua)
local SYMBOLS2 = "=\\<"

local InputText = require("ui/widget/inputtext")
local KeyboardEn = require("pbui/widgets/keyboarden")
local Language = require("ui/language")
local Patch = require("pbui/base/patch")
local VirtualKeyboard = require("ui/widget/virtualkeyboard")
-- Where KOReader requires its layouts from: the firmware's English is put there, under a
-- name of its own, for keyboards to load in place of KOReader's
local STOCK_EN = "pbui_en_keyboard"
package.loaded["ui/data/keyboardlayouts/" .. STOCK_EN] = KeyboardEn

local function active()
    local ReaderUI = package.loaded["apps/reader/readerui"]
    return ReaderUI and ReaderUI.instance ~= nil
end

-- Above the keys: the black line, the keys dp(9.66) down. Below them, dp(9.2). (The
-- firmware has its word suggestions between the line and the keys, `stock-keyboard` and
-- `stock-keyboard-suggest`: a strip dp(49.7) high and a #555555 line. KOReader has no
-- suggestions, so the strip is left out; the comment dialog takes its height.)
local TOP, BOTTOM = 9.66, 9.2
Keyboard.STRIP = 49.7

-- The geometry, for a keyboard of n rows: keys as tall as the firmware's (shorter in
-- landscape: `stock-comment-landscape`), unless that would take more than half the
-- screen's height. KOReader's layouts have a
-- row more than the firmware's (its number row).
local function sizes(rows)
    local gap = dp(8.3)
    local margin = dp(9.66)
    local key_h = Screen:getWidth() > Screen:getHeight() and dp(44.6) or dp(55.6)
    local most = math.floor(Screen:getHeight() * 0.5)
    local fit = math.floor((most - dp(TOP) - dp(BOTTOM) - (rows - 1) * gap) / rows)
    return gap, margin - gap, math.min(key_h, fit)
end

-- A box with all four corners rounded: filled, then a 1 px outline. Corners pixel by
-- pixel through Draw.pixel (draw.lua, "Two device pitfalls", 1).
local function roundedBox(bb, x, y, w, h, radius, color, fill)
    Draw.fill(bb, x + radius, y, w - 2 * radius, h, fill)
    Draw.fill(bb, x, y + radius, radius, h - 2 * radius, fill)
    Draw.fill(bb, x + w - radius, y + radius, radius, h - 2 * radius, fill)
    Draw.fill(bb, x + radius, y, w - 2 * radius, 1, color)
    Draw.fill(bb, x + radius, y + h - 1, w - 2 * radius, 1, color)
    Draw.fill(bb, x, y + radius, 1, h - 2 * radius, color)
    Draw.fill(bb, x + w - 1, y + radius, 1, h - 2 * radius, color)
    Draw.corner(bb, x, y, radius, radius, false, false, color, fill)
    Draw.corner(bb, x + w - radius, y, radius, radius, true, false, color, fill)
    Draw.corner(bb, x, y + h - radius, radius, radius, false, true, color, fill)
    Draw.corner(bb, x + w - radius, y + h - radius, radius, radius, true, true, color, fill)
end

-- What a key shows: an icon (name, pressed name, black key) or text (text, face, colour)
local function look(key)
    local keyboard = key.keyboard
    local label = key.label
    if label == SHIFT then
        -- Shift on for one letter looks the same: only the letters change
        return { icon = "keyboard_shift" }
    elseif label == CAPS then
        return { icon = "keyboard_caps_lock" }
    elseif label == SYMBOLS2 then
        return { icon = "keyboard_symbols_layer" }
    elseif label == BACKSPACE then
        return { icon = "keyboard_backspace" }
    elseif label == GLOBE then
        return { icon = "keyboard_language" }
    elseif label == ENTER and keyboard.inputbox and keyboard.inputbox.pbui_enter_label then
        -- The firmware names Enter for what it does in some boxes ("Search")
        return {
            text = keyboard.inputbox.pbui_enter_label,
            face = Theme.facePoints(10, true),
            black = true,
        }
    elseif label == ENTER then
        return { icon = "keyboard_return_in", black = true }
    elseif label == SYM and keyboard.symbolmode_keys[label] ~= nil then
        return { text = keyboard.symbolmode and "ABC" or "?123", face = Theme.face("body") }
    elseif label == SPACE and key.key == " " then
        local name =
            Language:getLanguageName(G_reader_settings:readSetting("keyboard_layout") or "en")
        return { text = name, face = Theme.face("body"), color = SPACE_TEXT }
    elseif key.icon then
        -- KOReader's own drawing of a layout's icon
        return { own = true }
    end
    local face = Theme.facePoints(10, true)
    -- words: "Äéß", "ABC"
    if #label > 1 and label:find("^[%w%p ]+$") then face = Theme.face("body") end
    -- KOReader's second symbol (what a swipe up types), small at the top right
    return { text = label, face = face, alt = key.alt_label }
end

-- A rounded outline only, 1 px, its corners radius r
local function outlineBox(bb, x, y, w, h, radius, color)
    Draw.fill(bb, x + radius, y, w - 2 * radius, 1, color)
    Draw.fill(bb, x + radius, y + h - 1, w - 2 * radius, 1, color)
    Draw.fill(bb, x, y + radius, 1, h - 2 * radius, color)
    Draw.fill(bb, x + w - 1, y + radius, 1, h - 2 * radius, color)
    Draw.corner(bb, x, y, radius, radius, false, false, color)
    Draw.corner(bb, x + w - radius, y, radius, radius, true, false, color)
    Draw.corner(bb, x, y + h - radius, radius, radius, false, true, color)
    Draw.corner(bb, x + w - radius, y + h - radius, radius, radius, true, true, color)
end

local function paintKey(key, frame, bb, x, y)
    local w, h = key.width, key.height
    frame.dimen = Geom:new { x = x, y = y, w = w, h = h }
    local key_look = key.pbui_look
    -- The firmware outlines a pressed key rather than filling it, in day and night mode:
    -- the key as it is, a thick outline round it (and less of the screen to change, quicker)
    local outlined = (frame.inner_bordersize or 0) > 0
    local black = key_look.black
    local radius = dp(1.84)
    roundedBox(
        bb,
        x,
        y,
        w,
        h,
        radius,
        black and Theme.BLACK or BORDER,
        black and Theme.BLACK or Theme.WHITE
    )
    local rect = frame.dimen
    if key_look.icon then
        if not Draw.icon(bb, key_look.icon, rect) then
            Draw.text(
                bb,
                key.label,
                Theme.face("body"),
                rect,
                nil,
                black and Theme.WHITE or Theme.BLACK
            )
        end
    elseif key_look.own then
        -- KOReader's label widget, centred in the key
        local content = frame[1]
        if content then
            local cs = content:getSize()
            content:paintTo(bb, x + math.floor((w - cs.w) / 2), y + math.floor((h - cs.h) / 2))
        end
    else
        local color = key_look.color or Theme.BLACK
        if black then color = Theme.WHITE end
        Draw.text(
            bb,
            key_look.text,
            key_look.face,
            Geom:new { x = x + dp(2), y = y, w = w - dp(4), h = h },
            nil,
            color
        )
        if key_look.alt then
            local face = Theme.face("body_small")
            local line_h = math.floor(face.size * 1.4)
            Draw.text(
                bb,
                key_look.alt,
                face,
                Geom:new { x = x + dp(2), y = y + dp(1), w = w - dp(5), h = line_h },
                "right",
                black and Theme.WHITE or SPACE_TEXT
            )
        end
    end
    if outlined then
        local color = key_look.black and Theme.WHITE or Theme.BLACK
        for k = 0, dp(1.38) - 1 do
            outlineBox(bb, x + k, y + k, w - 2 * k, h - 2 * k, math.max(0, radius - k), color)
        end
    end
end

-- The key class isn't one of the module's exports: it's an upvalue of addKeys, which
-- makes the keys
local function keyClass(add_keys)
    for i = 1, 60 do
        local name, value = debug.getupvalue(add_keys, i)
        if not name then break end
        if name == "VirtualKey" then return value end
    end
end

-- Each key's frame paints the key
-- Shift tapped twice: caps lock, as the firmware's. KOReader's tap on shift is on for one
-- letter and a second tap turns it off (caps lock is a hold), so a second tap soon after
-- the first locks it instead. The key is rebuilt by the first tap (setLayer lays the keys
-- out again), so the first tap's time is kept on the keyboard.
local DOUBLE_TAP = time.s(0.7)
local function doubleTapShift(key)
    local keyboard = key.keyboard
    if key.label ~= SHIFT or keyboard.symbolmode or not key.callback then return end
    -- Not Patch: KOReader's callback is a closure over the key, which Patch's table (weak
    -- keys, but LuaJIT has no ephemerons) would keep from being freed
    local tapped = key.callback
    key.callback = function()
        local last = keyboard.pbui_shift_tapped
        keyboard.pbui_shift_tapped = nil
        if
            keyboard.shiftmode
            and keyboard.release_shift
            and last
            and time.since(last) < DOUBLE_TAP
        then
            keyboard.release_shift = false
            keyboard.shiftmode = false
            return keyboard:setLayer("Shift")
        end
        tapped()
        if keyboard.shiftmode then keyboard.pbui_shift_tapped = time.now() end
    end
end

-- KOReader's "ui" refreshes asked for while fn runs, made "fast" instead: on a PocketBook
-- "ui" is InkView's PartialUpdate and "fast" its DynamicUpdate, quick enough to keep up
-- with typing, and a key or a line of typed text is only black and white
local function asFast(fn, ...)
    local saved = UIManager.setDirty
    UIManager.setDirty = function(manager, widget, mode, ...)
        if mode == "ui" then
            mode = "fast"
        elseif type(mode) == "function" then
            local refresh = mode
            mode = function()
                local m, region, dither = refresh()
                if m == "ui" then m = "fast" end
                return m, region, dither
            end
        end
        return saved(manager, widget, mode, ...)
    end
    local result = { pcall(fn, ...) }
    UIManager.setDirty = saved
    if not result[1] then error(result[2], 0) end
    return unpack(result, 2)
end

local function patchKeyClass(VirtualKey)
    Patch.wrap(VirtualKey, "init", function(original, key, ...)
        original(key, ...)
        if not (key.keyboard and key.keyboard.pbui_styled) then return end
        key.pbui_look = look(key)
        doubleTapShift(key)
        local frame = key[1]
        Patch.replace(frame, "paintTo", function(f, bb, x, y)
            paintKey(key, f, bb, x, y)
        end)
    end)
    -- Pressed as the finger comes down, as the firmware's keys are. KOReader only knows a
    -- tap once the finger is lifted, then shows the press, yields 1 ms and lets it go: the
    -- panel, a couple of hundred ms behind, often never shows it. The press is shown on
    -- touch instead, and let go when the touch ends, however it ends
    local function letGo(key)
        if not key.pbui_touched then return end
        key.pbui_touched = nil
        UIManager:unschedule(key.pbui_let_go)
        key:invert(false)
    end
    -- (a second wrap of init: the touch's, "touch")
    Patch.wrap(VirtualKey, "init", function(original, key, ...)
        original(key, ...)
        if not (key.keyboard and key.keyboard.pbui_styled) then return end
        key.ges_events.TouchKey =
            { GestureRange:new { ges = "touch", range = key.ges_events.TapSelect[1].range } }
        -- A touch that never became a tap, hold or release (slid off the key, say)
        key.pbui_let_go = function()
            letGo(key)
        end
    end, "touch")
    Patch.replace(VirtualKey, "onTouchKey", function(key)
        if not key.pbui_let_go or not key.flash_keyboard or key.skiptap then return false end
        key.pbui_touched = true
        key:invert(true)
        UIManager:scheduleIn(3, key.pbui_let_go)
        return false
    end)
    Patch.wrap(VirtualKey, "onTapSelect", function(original, key, skip_flash, ...)
        if not key.pbui_touched then return original(key, skip_flash, ...) end
        -- Shown since the touch: let go before the key's action (which may lay out other
        -- keys), and no flash of KOReader's
        letGo(key)
        return original(key, true, ...)
    end)
    local handlers = { "onHoldSelect", "onHoldReleaseKey", "onPanReleaseKey", "onSwipeKey" }
    for _index, name in ipairs(handlers) do
        if VirtualKey[name] then
            Patch.wrap(VirtualKey, name, function(original, key, ...)
                letGo(key)
                return original(key, ...)
            end)
        end
    end

    -- A key let go is refreshed fast (its press is KOReader's "a2" already)
    Patch.wrap(VirtualKey, "update_keyboard", function(original, key, want_flash, ...)
        if want_flash or not (key.keyboard and key.keyboard.pbui_styled) then
            return original(key, want_flash, ...)
        end
        return asFast(original, key, want_flash, ...)
    end)
end

-- Keys with nothing on them, a row's last (the firmware's English has nine letters on
-- its second row and ten symbols: keyboard_en.lua), taken out of the row and the
-- keyboard's layout, so the row's other keys centre as the firmware's
local function removeBlankKeys(keyboard, frame)
    local rows = frame[1] and frame[1][1]
    if not rows then return end
    local row_index = 0
    for _index, row in ipairs(rows) do
        if row.resetLayout and row[1] and row[1].keyboard then
            row_index = row_index + 1
            local last = row[#row]
            if last.label == "" and last.key == "" and #row > 1 then
                table.remove(row) -- the key
                table.remove(row) -- the space before it
                row:resetLayout()
                local keys = keyboard.layout[row_index]
                if keys and keys[#keys] == last then table.remove(keys) end
                last:free()
            end
        end
    end
    rows:resetLayout()
end

-- The board as last painted (see addKeys), let go
local function freeBoard(keyboard)
    if keyboard.pbui_board then
        keyboard.pbui_board.buf:free()
        keyboard.pbui_board = nil
    end
end

-- Whether a key shows pressed (KOReader's inner_bordersize, see the header)
local function anyPressed(keyboard)
    for _i, row in ipairs(keyboard.layout or {}) do
        for _j, key in ipairs(row) do
            if key[1] and (key[1].inner_bordersize or 0) > 0 then return true end
        end
    end
    return false
end

function Keyboard.install()
    -- Done already (addKeys is the last to be wrapped, below): its class is no longer
    -- found in the wrapper, as it was in KOReader's own
    if Patch.original(VirtualKeyboard, "addKeys") then return end
    local VirtualKey = keyClass(VirtualKeyboard.addKeys)
    if not VirtualKey then
        logger.warn("pbui: KOReader's keyboard has changed, it keeps its own look")
        return
    end
    patchKeyClass(VirtualKey)

    -- The text, as it's typed, refreshed fast; its first drawing is the dialog's own
    Patch.wrap(InputText, "initTextBox", function(original, it, ...)
        if it._frame and it.keyboard and it.keyboard.pbui_styled then
            return asFast(original, it, ...)
        end
        return original(it, ...)
    end)

    -- The firmware's English in place of KOReader's, while a book is open: an instance's
    -- own map of languages to layouts, KOReader's with English changed
    local stock_map = setmetatable(
        { en = STOCK_EN },
        { __index = VirtualKeyboard.lang_to_keyboard_layout }
    )
    Patch.wrap(VirtualKeyboard, "init", function(original, keyboard, ...)
        keyboard.lang_to_keyboard_layout = active() and stock_map or nil
        return original(keyboard, ...)
    end)

    -- The firmware's ?123 and ABC always open its first symbols page and come back to
    -- lower case: in its English, they turn shift off (its second page is KOReader's
    -- symbols with shift)
    Patch.wrap(VirtualKeyboard, "setLayer", function(original, keyboard, key, ...)
        if key == "Sym" and keyboard.KEYS == KeyboardEn.keys then keyboard.shiftmode = false end
        return original(keyboard, key, ...)
    end)

    Patch.wrap(VirtualKeyboard, "onCloseWidget", function(original, keyboard, ...)
        freeBoard(keyboard)
        return original(keyboard, ...)
    end)

    -- The keyboard's sizes, before KOReader lays out the keys, then its frame
    Patch.wrap(VirtualKeyboard, "addKeys", function(original, keyboard, ...)
        if not active() then
            keyboard.pbui_styled = nil
            keyboard.key_padding, keyboard.padding = nil, nil -- the class's own again
            return original(keyboard, ...)
        end
        keyboard.pbui_styled = true
        -- The keys are laid out again (another layer, shift): the kept board is out of date
        freeBoard(keyboard)
        local gap, pad, key_h = sizes(#keyboard.KEYS)
        keyboard.key_padding = gap
        keyboard.padding = pad
        local rows = #keyboard.KEYS
        keyboard.height = rows * key_h + (rows + 1) * gap + 2 * pad
        local result = original(keyboard, ...)
        local frame = keyboard[1] and keyboard[1][1]
        if frame then
            removeBlankKeys(keyboard, frame)
            -- Its border white (it keeps the keys where KOReader put them), its
            -- background ours
            frame.color = Theme.WHITE
            frame.background = nil
            -- The margins above and below the keys: the keys sit gap below the
            -- frame's top padding (KOReader centres them in it)
            frame.padding_top = dp(TOP) - gap
            frame.padding_bottom = dp(BOTTOM) - gap
            frame.dimen = frame:getSize()
            keyboard.dimen = frame.dimen
            Patch.wrap(frame, "paintTo", function(frame_paint, frame_widget, bb, x, y)
                local size = frame_widget:getSize()
                -- KOReader repaints the board whenever anything under it is (the text
                -- box above it, at every letter typed): the board as last painted, while
                -- it can't have changed, rather than every key again
                local board = keyboard.pbui_board
                local pressed = anyPressed(keyboard)
                if
                    board
                    and not pressed
                    and board.x == x
                    and board.y == y
                    and board.inverse == bb:getInverse()
                    and board.type == bb:getType()
                then
                    Draw.copyRaw(bb, board.buf, x, y, 0, 0, size.w, size.h)
                    return
                end
                Draw.fill(bb, x, y, size.w, size.h, Theme.WHITE)
                frame_paint(frame_widget, bb, x, y)
                Draw.fill(bb, x, y, size.w, 1, Theme.BLACK)
                -- Kept unless a key shows pressed (its press and release repaint it alone)
                if pressed then return end
                freeBoard(keyboard)
                local buf = Draw.buffer(size.w, size.h, bb)
                Draw.copyRaw(buf, bb, 0, 0, x, y, size.w, size.h)
                keyboard.pbui_board =
                    { buf = buf, x = x, y = y, inverse = bb:getInverse(), type = bb:getType() }
            end)
        end
        return result
    end)
end

return Keyboard
