--[[--
The firmware's dictionary panel (DictionaryMain.qml, Dictionary.qml,
DictionaryCustomPanel.qml), in place of KOReader's quick lookup window for dictionary
results: docked across the screen, dp(226) high, with a white fade dp(30) deep over the page
beside it. A lookup puts it at the bottom, even over the word, as the firmware's reader
does; in dictionary mode it goes to the top for a word in the lower half, so the word
stays in sight (DictionaryView.qml's isOnTop), pinned or not.

- Its frame (DictionaryCustomPanel): a black line at its outer edge (3 px at the top, 4 at
  the bottom), the header, a line, the body, a line; at the header's right, after a line,
  the exit cell, pixelsFromDesign(142) wide.
- The header: the word (bold, larger), then to the right the
  marker (save to the notes; the remove marker when the word has a dictionary note), choose
  dictionary and ···, and × in the exit cell.
- The definition scrolls with the finger (A2 and a scroll bar), pixelsFromDesign(40) in
  from the sides and 16 from top and bottom, at the size ···'s font size sets.
- The word is underlined in the text with the selection's bar.
- Font size (from ···) covers the header with the firmware's ScrollerSubmitPanel: −, a
  slider, +, the size in points, and done in the exit cell; the definition follows it.

Other panels in the same frame (the definitions to save, defselect.lua) replace
layoutHeader, paintHeader, renderContent and onBodyTap.

The speaker (text-to-speech) is left out; the pin and the exit icon are dictionary mode's.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HtmlBoxWidget = require("ui/widget/htmlboxwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local DragScroll = require("pbui/dragscroll")
local Draw = require("pbui/draw")
local Slider = require("pbui/slider")
local Theme = require("pbui/theme")

local dp, fd = Theme.dp, Theme.fromDesign

local DictPanel = InputContainer:extend{
    name = "pbui_dict_panel",
    -- The word looked up, and KOReader's results for it (nil: none found)
    word = nil,
    results = nil,
    -- The word's boxes on the screen, to underline it and keep clear of it
    boxes = nil,
    -- The word already has a dictionary note: the marker removes it
    has_note = false,
    -- Dictionary mode's: the pin is shown, and the exit icon leaves the mode
    mode = false,
    pinned = false,
    -- Called with "marker", "choose", "more", "pin", "exit" (the panel's own)
    on_action = nil,
    -- Called when it's closed
    on_close = nil,
    -- Dictionary mode's: a tap and a swipe on the page beside the panel go to the mode
    -- (dictmode.lua) instead of closing it
    on_page_tap = nil,
    on_page_gesture = nil,
}

local PANEL_H = 226     -- dp
local FADE_H = 30       -- dp
local BAR = 8           -- the word's underline, px on the Era Color

-- The definition's size, points, and its line spacing: on the Era Color's capture, Roboto
-- about 51.5 px with lines 61 px apart, left-aligned. ···'s font size changes the size.
DictPanel.FONT_PT = 10.65
DictPanel.FONT_MIN, DictPanel.FONT_MAX = 6, 20
local DEF_LINE = 0.18
local FONT_SETTING = "pbui_dict_font_pt"

function DictPanel.fontSize()
    return G_reader_settings:readSetting(FONT_SETTING) or DictPanel.FONT_PT
end

function DictPanel:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    local range = self.dimen
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = range } },
        Hold = { GestureRange:new{ ges = "hold", range = range } },
        Pan = { GestureRange:new{ ges = "pan", range = range } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = range } },
        Swipe = { GestureRange:new{ ges = "swipe", range = range } },
    }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.index = self.index or 1
    self.font_pt = DictPanel.fontSize()
    self.scroll = DragScroll:new{
        area = function() return self.body end,
        height = function() return self.content and self.content:getHeight() + 2 * self.pad_v or 0 end,
        redraw = function(mode) self:redraw(self.body, mode) end,
    }
    self:layout()
end

function DictPanel:result()
    local r = self.results and self.results[self.index]
    if r and not r.no_result then return r end
end

function DictPanel:layout()
    local sw, sh = self.dimen.w, self.dimen.h
    -- At the bottom; in dictionary mode at the top for a word in the lower half (see above)
    local word_y = self.boxes and self.boxes[1] and self.boxes[1].y
    self.at_top = self.mode and word_y ~= nil and word_y > sh / 2 or false
    local ph = dp(PANEL_H)
    local py = self.at_top and 0 or sh - ph
    self.panel = Geom:new{ x = 0, y = py, w = sw, h = ph }
    local top_line = self.at_top and 3 or 4
    self.lines = {
        Geom:new{ x = 0, y = py, w = sw, h = top_line },
    }
    local hy = py + top_line
    self.header = Geom:new{ x = 0, y = hy, w = sw, h = Theme.icon_size + dp(2) }
    local mid_y = hy + self.header.h
    table.insert(self.lines, Geom:new{ x = 0, y = mid_y, w = sw, h = dp(1) })
    table.insert(self.lines, Geom:new{ x = 0, y = py + ph - dp(1), w = sw, h = dp(1) })
    self.body = Geom:new{ x = 0, y = mid_y + dp(1), w = sw, h = py + ph - dp(1) - (mid_y + dp(1)) }
    self.exit_w = fd(142)
    self.exit_line = Geom:new{ x = sw - self.exit_w - 1, y = hy, w = 1, h = self.header.h }
    self.pad_h, self.pad_v = fd(40), fd(16)
    self.fade = Geom:new{ x = 0, y = self.at_top and py + ph or py - dp(FADE_H), w = sw, h = dp(FADE_H) }
    self.bar_h = math.max(1, math.floor(BAR * Theme.dp_scale / 2.175 + 0.5))
    self:layoutHeader()
    self:renderContent()
end

-- A header button: its icon centred in the header's height at x
function DictPanel:addButton(action, name, pressed, x, w)
    local icon = Theme.icon_size
    local b = { action = action, icon = name, pressed = pressed,
                rect = Geom:new{ x = x, y = self.header.y + math.floor((self.header.h - icon) / 2), w = w or icon, h = icon } }
    table.insert(self.buttons, b)
    return b
end

-- The exit cell's button
function DictPanel:addExit(action, name, pressed)
    local icon = Theme.icon_size
    local ex = self.dimen.w - self.exit_w
    return self:addButton(action, name, pressed, ex + math.floor((self.exit_w - icon) / 2))
end

function DictPanel:layoutHeader()
    self.buttons = {}
    if self.font_mode then return self:layoutFontHeader() end
    local icon = Theme.icon_size
    self:addExit("exit", self.mode and "exit" or "tts_close", self.mode and "wb_exit_inv" or "tts_close_inv")
    -- To the right: marker, choose dictionary, (pin,) ···; 18 px apart on the Era Color
    local gap = dp(8.28)
    local right = {
        self.has_note and { "marker", "remove_marker", "remove_marker" }
            or { "marker", "marker_translation_note", "marker_translation_note_inv" },
        { "choose", "check_dictionary", "check_dictionary_inv" },
    }
    if self.mode then
        table.insert(right, self.pinned and { "pin", "dic_sticked_ok", "dic_sticked_ok_inv" }
            or { "pin", "dic_sticked", "dic_sticked_inv" })
    end
    table.insert(right, { "more", "more", "more_inv" })
    local x = self.exit_line.x - gap - #right * icon - (#right - 1) * gap
    self.right_x = x
    for _, r in ipairs(right) do
        self:addButton(r[1], r[2], r[3], x)
        x = x + icon + gap
    end
    -- The word, bold, from the left. The firmware's pencil after it (and a tap on the word)
    -- opens its list of the dictionary's lexemes, which KOReader's dictionaries can't give:
    -- left out
    self.word_face = Theme.face("body_large", true)
    self.word_x = fd(40)
    self.word_w = math.min(self.right_x - self.word_x - gap, Draw.textWidth(self.word or "", self.word_face))
    self.word_rect = Geom:new{ x = self.word_x, y = self.header.y, w = self.word_w, h = self.header.h }
end

-- Font size: −, the slider, +, the size, and done (Dictionary.qml's fontScrollerPanel)
function DictPanel:layoutFontHeader()
    local icon = Theme.icon_size
    self:addExit("font_done", "done", "done_inv")
    self.value_face = Theme.face("body")
    local value_w = Draw.textWidth("20pt", self.value_face) + fd(20)
    local left = fd(40)
    local right = self.exit_line.x - fd(30)
    self:addButton("font_minus", "minus", "minus_inv", left)
    local plus_x = right - value_w - icon
    self:addButton("font_plus", "plus", "plus_inv", plus_x)
    self.value_rect = Geom:new{ x = plus_x + icon, y = self.header.y, w = value_w, h = self.header.h }
    local slider = Slider:new{ pointer = "fw2_slider_icon", dot = fd(10), thin = math.floor(dp(1.6) + 0.5), rect = Geom:new{} }
    local ph = slider.pointer_size.h
    local sx = left + icon + fd(10)
    slider.rect = Geom:new{ x = sx, y = self.header.y + math.floor((self.header.h - ph) / 2), w = plus_x - fd(10) - sx, h = ph }
    self.slider = slider
end

function DictPanel:setFontMode(on)
    self.font_mode = on or nil
    self:layoutHeader()
    self:redraw(self.header)
end

function DictPanel:setFont(pt)
    pt = math.max(DictPanel.FONT_MIN, math.min(DictPanel.FONT_MAX, math.floor(pt + 0.5)))
    if pt == self.font_pt then return end
    self.font_pt = pt
    G_reader_settings:saveSetting(FONT_SETTING, pt)
    self:renderContent()
    self:redraw(self.panel)
end

-- The definition, drawn once into a buffer of its own, which the body shows a slice of
function DictPanel:renderContent()
    if self.content then
        self.content:free()
        self.content = nil
    end
    self.scroll.offset = 0
    local r = self:result()
    local cw = self.body.w - 2 * self.pad_h
    local face = Theme.face_points(self.font_pt)
    local widget, h
    if not r then
        -- The firmware's message, dp(40) down, centred
        widget = TextBoxWidget:new{ text = _("No results found"), face = face, width = cw, alignment = "center" }
        h = widget:getSize().h + dp(40)
    elseif r.is_html then
        local tall = 20 * self.body.h
        widget = HtmlBoxWidget:new{ dimen = Geom:new{ w = cw, h = tall } }
        local DictQuickLookup = require("ui/widget/dictquicklookup")
        local css = DictQuickLookup.getHtmlDictionaryCss({ css = r.css })
        widget:setContent(r.definition, css, Theme.pointsToPixels(self.font_pt), nil, nil, r.dictionary_resource_directory)
        h = widget:getSinglePageHeight() or tall
        widget.dimen.h = math.max(1, h)
    else
        widget = TextBoxWidget:new{ text = r.definition or "", face = face, width = cw, line_height = DEF_LINE }
        h = widget:getSize().h
    end
    local bb = Blitbuffer.new(cw, math.max(1, h), Screen.bb:getType())
    bb:fill(Blitbuffer.COLOR_WHITE)
    widget:paintTo(bb, 0, r and 0 or dp(40))
    widget:free()
    self.content = bb
end

-- Painting -------------------------------------------------------------------------------

function DictPanel:region()
    local r = self.panel:combine(self.fade)
    for _, box in ipairs(self.boxes or {}) do
        r = r:combine(Geom:new{ x = box.x, y = box.y, w = box.w, h = box.h + self.bar_h })
    end
    return r
end

function DictPanel:paintButtons(bb)
    for _, b in ipairs(self.buttons) do
        if self.pressed == b and b.pressed == b.icon then
            Draw.iconInverted(bb, b.icon, b.rect)
        else
            Draw.icon(bb, self.pressed == b and b.pressed or b.icon, b.rect)
        end
    end
end

function DictPanel:paintHeader(bb)
    if self.font_mode then
        Draw.text(bb, string.format("%dpt", math.floor(self.font_pt + 0.5)), self.value_face, self.value_rect)
        local f = (self.font_pt - DictPanel.FONT_MIN) / (DictPanel.FONT_MAX - DictPanel.FONT_MIN)
        self.slider:paintTo(bb, f)
    else
        Draw.text(bb, self.word or "", self.word_face, self.word_rect, "left")
    end
    self:paintButtons(bb)
end

function DictPanel:paintTo(bb)
    -- The word, underlined in the text
    for _, box in ipairs(self.boxes or {}) do
        bb:paintRect(box.x, box.y + box.h, box.w, self.bar_h, Theme.BLACK)
    end
    -- The fade over the page beside it: lighter toward the panel (#20FFFFFF to #D0FFFFFF)
    local f = self.fade
    for i = 0, f.h - 1 do
        local t = (i + 0.5) / f.h
        local alpha = (0x20 + (0xD0 - 0x20) * t) / 255
        local y = self.at_top and f.y + f.h - 1 - i or f.y + i
        bb:lightenRect(f.x, y, f.w, 1, alpha)
    end
    local p = self.panel
    bb:paintRect(p.x, p.y, p.w, p.h, Theme.WHITE)
    for _, l in ipairs(self.lines) do bb:paintRect(l.x, l.y, l.w, l.h, Theme.BLACK) end
    local e = self.exit_line
    bb:paintRect(e.x, e.y, e.w, e.h, Theme.BLACK)
    self:paintHeader(bb)
    -- The body's slice
    local body = self.body
    local c = self.content
    if c then
        local top = self.pad_v - self.scroll.offset
        local src_y = math.max(0, -top)
        local dst_y = body.y + math.max(0, top)
        local h = math.min(c:getHeight() - src_y, body.y + body.h - dst_y)
        if h > 0 then
            bb:blitFrom(c, body.x + self.pad_h, dst_y, 0, src_y, c:getWidth(), h)
        end
    end
    self.scroll:paintBar(bb, body)
end

-- Showing and closing --------------------------------------------------------------------

function DictPanel:show()
    UIManager:show(self, "ui", self:region())
end

function DictPanel:redraw(rect, mode)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.panel end)
end

function DictPanel:onClose()
    if self.closed then return true end
    self.closed = true
    self.scroll:cancel()
    UIManager:close(self, "ui", self:region())
    if self.content then
        self.content:free()
        self.content = nil
    end
    if self.on_close then self.on_close() end
    return true
end

--- Shows another result
function DictPanel:showResult(index)
    self.index = index
    self:renderContent()
    self:redraw(self.panel)
end

--- The marker's state, after a note is saved or removed
function DictPanel:setHasNote(has)
    self.has_note = has or false
    if not self.font_mode then self:layoutHeader() end
    self:redraw(self.header)
end

-- Input ----------------------------------------------------------------------------------

local function inside(pos, r)
    return pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end
DictPanel.inside = inside

function DictPanel:press(b)
    self.pressed = b
    UIManager:setDirty(self, function() return "fast", b.rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        self.pressed = nil
        self:redraw(b.rect)
        self:onButton(b)
    end)
    return true
end

function DictPanel:onButton(b)
    local a = b.action
    if a == "exit" and not self.mode then
        self:onClose()
    elseif a == "font_done" then
        self:setFontMode(false)
    elseif a == "font_minus" then
        self:setFont(self.font_pt - 1)
    elseif a == "font_plus" then
        self:setFont(self.font_pt + 1)
    else
        self.on_action(a, b)
    end
end

-- A tap in the body: nothing here (the definitions to save toggle one)
function DictPanel:onBodyTap(pos) end -- luacheck: ignore

function DictPanel:onTap(_, ges)
    if self.scroll.dragging then return true end
    local pos = ges.pos
    if not inside(pos, self.panel) then
        if self.on_page_tap then
            self.on_page_tap(ges)
            return true
        end
        return self:onClose()
    end
    for _, b in ipairs(self.buttons) do
        -- Each button answers across the header's height
        local r = Geom:new{ x = b.rect.x, y = self.header.y, w = b.rect.w, h = self.header.h }
        if inside(pos, r) then return self:press(b) end
    end
    if self.font_mode and inside(pos, self.slider.rect) then
        self:setFont(DictPanel.FONT_MIN + self.slider:fractionAt(pos.x) * (DictPanel.FONT_MAX - DictPanel.FONT_MIN))
        return true
    end
    if inside(pos, self.body) then self:onBodyTap(pos) end
    return true
end

function DictPanel:onHold(_, ges)
    -- In dictionary mode a long press does nothing, as the firmware's
    if inside(ges.pos, self.panel) or self.mode then return true end
    return self:onClose()
end

function DictPanel:onPan(_, ges)
    if self.font_mode and inside(ges.start_pos or ges.pos, self.header) then
        self:setFont(DictPanel.FONT_MIN + self.slider:fractionAt(ges.pos.x) * (DictPanel.FONT_MAX - DictPanel.FONT_MIN))
        return true
    end
    self.scroll:onPan(ges)
    return true
end

function DictPanel:onPanRelease()
    self.scroll:onPanRelease()
    return true
end

function DictPanel:onSwipe(_, ges)
    if self.scroll:onSwipe(ges) then return true end
    if not inside(ges.pos, self.panel) then
        if self.on_page_gesture then
            self.on_page_gesture(ges)
            return true
        end
        return self:onClose()
    end
    return true
end

--- Dictionary mode's pin, on or off
function DictPanel:setPinned(pinned)
    self.pinned = pinned
    if not self.font_mode then self:layoutHeader() end
    self:redraw(self.header)
end

--- After the page turns under a pinned panel: the word's underline is gone with it
function DictPanel:forgetWord()
    local old = self:region()
    self.boxes = nil
    UIManager:setDirty(nil, "ui", old)
end

function DictPanel:onSetDimensions()
    return self:onClose()
end

return DictPanel
