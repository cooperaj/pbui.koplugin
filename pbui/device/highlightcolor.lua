--[[--
Coloured highlights as the firmware's reader shows them, day and night.

Night mode. KOReader's night mode on PocketBook is software: the screen's buffer is
flagged inverted. On a flagged buffer, ReaderView:drawHighlightRect doesn't multiply a
coloured highlight in (MUL on a black page is black); it blends the colour over the
inverted page at the lighten factor (0.2 by default): the page shows through faint, the
text white. The firmware's reader leaves a highlight out of night mode instead: its text
is black on the full colour, as in day mode, inside the dark page.

So on a flagged buffer, the blend KOReader asks for is done as that: the rect's stored
bytes inverted back (the day page: black text on white), then multiplied by the colour,
as KOReader's day-mode multiplyRectRGB. The colour is the one KOReader blends (its
inverse undone); the lighten factor is left out, as day mode's multiply leaves it out.
The rest of KOReader's drawHighlightRect (which drawer, the height setting, note marks)
is its own: this is a stand-in for the buffer it's given, as FastBlit's.

Day mode (and the highlight above). On colour PocketBooks, KOReader v2026.07.2 refreshes
a page with colour on it (the view's dithered flag: coloured highlights, pictures) with
InkView's PartialUpdate, the HQ colour waveform (PartialUpdateHQ) only on a flashing
refresh: highlights come out duller than the firmware's. koreader-base #2605 ("Always use
HQ update for color content on Pocketbook") refreshes colour with PartialUpdateHQ, and the
area colour was in until a page-sized refresh without colour. Until the device's KOReader
has that (its framebuffer gains panel_has_color), the same is done here: a non-flashing
partial refresh of colour, or over a panel colour was last shown on, goes the way of its
flashing counterpart (PartialUpdateHQ on that base), the flag kept from the dithered hint
in place of #2605's pixel scan. And a fast refresh drops the dithered hint, as #2613 does.

The rules, then, for a non-flashing partial refresh on such a PocketBook (installRefresh):
- HQ when it carries colour, or the panel showed colour there last;
- plain for an overlay opening over the page (Overlay:showOver, setting plainRefresh): its
  page beneath only dimmed or faded, its colour refreshed when it closes. Colour of the
  overlay's own (a menu's swatches) still gets HQ, unless the page is faded under it at
  once (a dialog: `faded`), where anything coloured in that refresh is the faded page;
- plain for the whole screen again just after a full refresh with no input since (a book
  opening repaints twice after its full refresh, which flashed already).
]]

local Blitbuffer = require("ffi/blitbuffer")
local bit = require("bit")
local ffi = require("ffi")

local HighlightColor = {}

local RGB24, RGB32 = Blitbuffer.TYPE_BBRGB24, Blitbuffer.TYPE_BBRGB32
local u8p = ffi.typeof("uint8_t *")

local rshift = bit.rshift
-- div255 as KOReader's (ffi/blitbuffer.lua)
local function div255(v)
    v = v + 128
    return rshift(rshift(v, 8) + v, 8)
end

--- The stored bytes of bb's rect (x, y, w, h, as drawn: rotation applied) inverted, then
--- multiplied by r, g, b: a day-mode coloured highlight inside a night-mode (flagged)
--- buffer. RGB32's alpha kept.
function HighlightColor.dayRect(bb, x, y, w, h, r, g, b)
    x, y, w, h = bb:getBoundedRect(x, y, w, h)
    if w <= 0 or h <= 0 then return end
    local t = bb:getType()
    if (t == RGB24 or t == RGB32) and not bb:canUseCbb() then
        -- Each pixel on its own, so the physical rect does whatever the rotation
        local px, py, pw, ph = bb:getPhysicalRect(x, y, w, h)
        local bytes = t == RGB32 and 4 or 3
        local stride = tonumber(bb.stride)
        local p = ffi.cast(u8p, bb.data) + py * stride + px * bytes
        for row = 0, ph - 1 do
            local d = p + row * stride
            for i = 0, (pw - 1) * bytes, bytes do
                d[i] = div255((255 - d[i]) * r)
                d[i + 1] = div255((255 - d[i + 1]) * g)
                d[i + 2] = div255((255 - d[i + 2]) * b)
            end
        end
        return
    end
    -- Anything else (the C blitter, other types): KOReader's own fills on the stored
    -- bytes, the flag off around them
    local inverse = bb:getInverse()
    bb:setInverse(0)
    bb:invertRect(x, y, w, h)
    bb:multiplyRectRGB(x, y, w, h, Blitbuffer.ColorRGB24(r, g, b))
    bb:setInverse(inverse)
end

-- A stand-in for the buffer drawHighlightRect is given: on a flagged one, its coloured
-- blend is a day-mode highlight; everything else the buffer's own
local function standIn(target)
    return setmetatable({
        blendRectRGB32 = function(_, x, y, w, h, color)
            if color and target:getInverse() == 1 then
                -- KOReader blends the inverse of the highlight's colour
                local c = color:getColorRGB32()
                return HighlightColor.dayRect(target, x, y, w, h, 255 - c.r, 255 - c.g, 255 - c.b)
            end
            return target:blendRectRGB32(x, y, w, h, color)
        end,
    }, {
        __index = function(_, k)
            local v = target[k]
            if type(v) ~= "function" then return v end
            return function(_, ...)
                return v(target, ...)
            end
        end,
    })
end

--- ReaderView:drawHighlightRect given the stand-in. A stand-in itself may be given
--- (FastBlit's): it's wrapped the same, its methods reached through it.
local function installView()
    local ReaderView = require("apps/reader/modules/readerview")
    if ReaderView.highlightcolor_drawHighlightRect then return end
    local own = ReaderView.drawHighlightRect
    ReaderView.highlightcolor_drawHighlightRect = own
    ReaderView.drawHighlightRect = function(view, bb, ...)
        return own(view, standIn(bb), ...)
    end
end

--- Whether the screen's KOReader is a colour PocketBook's without koreader-base #2605
--- (its framebuffer has no panel_has_color)
function HighlightColor.needsHQ(screen)
    return screen.device
            and screen.device.hasColorScreen
            and screen.device:hasColorScreen()
            and screen.refreshFlashPartialImp ~= nil
            and screen.panel_has_color == nil
            and require("device"):isPocketBook()
            and true
        or false
end

-- The non-flashing partial refreshes and their flashing (HQ) counterparts
local HQ_OF = { refreshPartialImp = "refreshFlashPartialImp", refreshUIImp = "refreshFlashUIImp" }

-- The region of a popup's opening refresh, to go plain (HighlightColor.plainRefresh)
local plain_rect

--- The next refresh over rect (a popup opening over the screen, its dimmed page beneath)
--- isn't upgraded to HQ for colour shown before: that flashes, and the popup's closing
--- refresh, colour and all, comes soon after. One carrying colour itself still is, unless
--- force: a faded dialog opening as a menu closes (the menu's page beneath is drawn again
--- with its colour, but faded at once under the dialog, its colour back when it closes).
function HighlightColor.plainRefresh(rect, force)
    plain_rect = rect and { x = rect.x, y = rect.y, w = rect.w, h = rect.h, force = force } or nil
end

--- The screen's non-flashing partial refreshes of colour (or over colour last shown) go
--- the way of their flashing counterparts (HQ), where HighlightColor.needsHQ(screen)
function HighlightColor.installRefresh(screen)
    if not HighlightColor.needsHQ(screen) or screen.highlightcolor_hq then return end
    screen.highlightcolor_hq = true
    -- Whether colour was last shown on the panel (#2605's panel_has_color)
    local panel_color = false
    -- Whether the whole screen was just shown in full (KOReader's full refresh: colour and
    -- all as it should be), with no input and no smaller refresh since. A refresh of the
    -- whole screen then draws what's already there: the device's show / foreground events
    -- on opening a book repaint everything twice after the full refresh, which went HQ, two
    -- flashes more. Kept plain. (A repaint bringing new colour with no input after a full
    -- refresh would go plain too; none is known.)
    local fresh = false
    local own_full = screen.refreshFullImp
    if own_full then
        screen.highlightcolor_refreshFullImp = own_full
        screen.refreshFullImp = function(fb, ...)
            fresh = true
            return own_full(fb, ...)
        end
        local UIManager = require("ui/uimanager")
        if not UIManager.highlightcolor_input then
            local own_input = UIManager.handleInputEvent
            UIManager.highlightcolor_input = own_input
            UIManager.handleInputEvent = function(um, ...)
                fresh = false
                return own_input(um, ...)
            end
        end
    end
    for name, hq_name in pairs(HQ_OF) do
        local own, hq = screen[name], screen[hq_name]
        screen["highlightcolor_" .. name] = own
        screen[name] = function(fb, x, y, w, h, dither)
            local color = dither and true or false
            local use_hq = color or panel_color
            -- A popup opening (HighlightColor.plainRefresh): not upgraded for colour beneath
            local plain = plain_rect
            if
                plain
                and x
                and w
                and x <= plain.x
                and y <= plain.y
                and x + w >= plain.x + plain.w
                and y + h >= plain.y + plain.h
            then
                plain_rect = nil
                if not color or plain.force then use_hq = false end
            end
            local bb = fb.full_bb or fb.bb
            -- The whole screen again, just after it was shown in full: plain
            local whole = bb and x and w and x <= 0 and y <= 0 and w >= bb.w and h >= bb.h
            if fresh and whole then
                use_hq = false
            elseif not whole then
                fresh = false
            end
            if bb and w and h and w * h >= bb.w * bb.h * 0.5 then
                panel_color = color
                plain_rect = nil -- a popup's that never came, not left for a later one
            elseif color then
                panel_color = true
            end
            if use_hq then return hq(fb, x, y, w, h, dither) end
            return own(fb, x, y, w, h, dither)
        end
    end
    -- A fast refresh (DynamicUpdate, black and white) without the colour boost, as
    -- koreader-base #2613: on v2026.07.2 a dithered one runs it over the whole screen,
    -- saved and put back (about 200 ms, a pressed button on a tab with colour)
    local own_fast = screen.refreshFastImp
    if own_fast then
        screen.highlightcolor_refreshFastImp = own_fast
        screen.refreshFastImp = function(fb, x, y, w, h)
            return own_fast(fb, x, y, w, h, false)
        end
    end
end

-- The firmware's marker colours (Qt's named colours, as its screenshots store them), for
-- KOReader's names the plugin gives them (Annotations.COLORS). KOReader's own are softer
-- (green #00AA66, purple #EE00FF, yellow #FFFF33, blue #0066FF).
HighlightColor.FIRMWARE = {
    yellow = "#FFFF00",
    purple = "#FF00FF", -- the firmware's magenta (pink)
    green = "#00FF00", -- its lime
    blue = "#00FFFF", -- its cyan
}

--- KOReader's palette (Blitbuffer.HIGHLIGHT_COLORS, which every KOReader version looks a
--- colour's name up in, after the user's own custom colours where it has them) given the
--- firmware's values for the plugin's colours
local function installPalette()
    for name, code in pairs(HighlightColor.FIRMWARE) do
        Blitbuffer.HIGHLIGHT_COLORS[name] = code
    end
end

function HighlightColor.install()
    installPalette()
    installView()
    HighlightColor.installRefresh(require("device").screen)
end

return HighlightColor
