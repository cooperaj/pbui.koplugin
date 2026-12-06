--[[--
The firmware's dictionary panel (DictionaryMain.qml, Dictionary.qml,
DictionaryCustomPanel.qml), in place of KOReader's quick lookup window for dictionary
results: docked across the screen, dp(226) high, with a white fade dp(30) deep over the page
beside it. A lookup puts it at the bottom, even over the word, as the firmware's reader
does; in dictionary mode it goes to the top for a word in the lower half, so the word
stays in sight (DictionaryView.qml's isOnTop), pinned or not.

- Its frame (DictionaryCustomPanel): a black line at its outer edge (3 px at the top, 4 at
  the bottom, in pixels as the QML gives them), the header, a line, the body, a line; at the
  header's right, after a line, the exit cell, pixelsFromDesign(142) wide.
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
local HtmlBoxWidget = require("ui/widget/htmlboxwidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local DictQuickLookup = require("ui/widget/dictquicklookup")
local DragScroll = require("pbui/widgets/dragscroll")
local Draw = require("pbui/base/draw")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Slider = require("pbui/widgets/slider")
local Theme = require("pbui/base/theme")

local dp, fd = Theme.dp, Theme.fromDesign

local DictPanel = Overlay:extend {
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

local PANEL_H = 226 -- dp
local FADE_H = 30 -- dp
local BAR = 3.68 -- the word's underline

-- The definition's size, points, and its line spacing: on the firmware's capture, Roboto
-- about dp(23.7) with lines dp(28) apart, left-aligned. ···'s font size changes the size.
DictPanel.FONT_MIN, DictPanel.FONT_MAX = 6, 20
local DEF_LINE = 0.18

function DictPanel:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    self:keys { Close = "Back" }
    self.index = self.index or 1
    self.font_pt = Options.dictFontPt()
    self.scroll = DragScroll:new {
        area = function()
            return self.body
        end,
        height = function()
            return self.content and self.content:getHeight() + 2 * self.pad_v or 0
        end,
        redraw = function(mode)
            self:redraw(self.body, mode)
        end,
    }
    self:layout()
    self:listen { "tap", "hold", "pan", "pan_release", "swipe" }
end

function DictPanel:result()
    local r = self.results and self.results[self.index]
    if r and not r.no_result then return r end
end

function DictPanel:layout()
    local screen_w, screen_h = self.dimen.w, self.dimen.h
    -- At the bottom; in dictionary mode at the top for a word in the lower half (see above)
    local word_y = self.boxes and self.boxes[1] and self.boxes[1].y
    self.at_top = self.mode and word_y ~= nil and word_y > screen_h / 2 or false
    local panel_h = dp(PANEL_H)
    local panel_y = self.at_top and 0 or screen_h - panel_h
    self.panel = Geom:new { x = 0, y = panel_y, w = screen_w, h = panel_h }
    -- In pixels, not dp, as DictionaryCustomPanel.qml has it
    local top_line = self.at_top and 3 or 4
    self.lines = {
        Geom:new { x = 0, y = panel_y, w = screen_w, h = top_line },
    }
    local header_y = panel_y + top_line
    self.header = Geom:new { x = 0, y = header_y, w = screen_w, h = Theme.icon_size + dp(2) }
    local mid_y = header_y + self.header.h
    table.insert(self.lines, Geom:new { x = 0, y = mid_y, w = screen_w, h = dp(1) })
    table.insert(
        self.lines,
        Geom:new { x = 0, y = panel_y + panel_h - dp(1), w = screen_w, h = dp(1) }
    )
    self.body = Geom:new {
        x = 0,
        y = mid_y + dp(1),
        w = screen_w,
        h = panel_y + panel_h - dp(1) - (mid_y + dp(1)),
    }
    self.exit_w = fd(142)
    self.exit_line =
        Geom:new { x = screen_w - self.exit_w - 1, y = header_y, w = 1, h = self.header.h }
    self.pad_h, self.pad_v = fd(40), fd(16)
    self.fade = Geom:new {
        x = 0,
        y = self.at_top and panel_y + panel_h or panel_y - dp(FADE_H),
        w = screen_w,
        h = dp(FADE_H),
    }
    self.bar_h = math.max(1, dp(BAR))
    self:relayoutHeader()
    self:renderContent()
end

-- A header button: its icon centred in the header's height at x
function DictPanel:addButton(action, name, pressed, x, w)
    local icon = Theme.icon_size
    local button = {
        action = action,
        icon = name,
        pressed = pressed,
        rect = Geom:new {
            x = x,
            y = self.header.y + math.floor((self.header.h - icon) / 2),
            w = w or icon,
            h = icon,
        },
    }
    table.insert(self.buttons, button)
    return button
end

-- The exit cell's button
function DictPanel:addExit(action, name, pressed)
    local icon = Theme.icon_size
    local ex = self.dimen.w - self.exit_w
    return self:addButton(action, name, pressed, ex + math.floor((self.exit_w - icon) / 2))
end

-- The header's buttons and what a tap takes there: each button across the header's height,
-- in the order they're tried, then (in font mode) the slider, which shows no press. Nothing
-- is live while a drag scrolls the definition. Every change of the header comes through here.
function DictPanel:relayoutHeader()
    self:layoutHeader()
    self.targets = {}
    for _i, button in ipairs(self.buttons) do
        table.insert(self.targets, {
            id = button,
            rect = button.rect,
            hit = Geom:new {
                x = button.rect.x,
                y = self.header.y,
                w = button.rect.w,
                h = self.header.h,
            },
            enabled = function()
                return not self.scroll.dragging
            end,
            action = function()
                self:redraw(button.rect)
                self:onButton(button)
            end,
        })
    end
    if self.font_mode then
        table.insert(self.targets, {
            rect = self.slider.rect,
            plain = true,
            enabled = function()
                return not self.scroll.dragging
            end,
            action = function(pos)
                self:setFont(
                    DictPanel.FONT_MIN
                        + self.slider:fractionAt(pos.x)
                            * (DictPanel.FONT_MAX - DictPanel.FONT_MIN)
                )
            end,
        })
    end
end

function DictPanel:layoutHeader()
    self.buttons = {}
    if self.font_mode then return self:layoutFontHeader() end
    local icon = Theme.icon_size
    self:addExit(
        "exit",
        self.mode and "exit" or "tts_close",
        self.mode and "wb_exit_inv" or "tts_close_inv"
    )
    -- To the right: marker, choose dictionary, (pin,) ···; dp(8.28) apart
    local gap = dp(8.28)
    local right = {
        self.has_note and { "marker", "remove_marker", "remove_marker" }
            or { "marker", "marker_translation_note", "marker_translation_note_inv" },
        { "choose", "check_dictionary", "check_dictionary_inv" },
    }
    if self.mode then
        table.insert(
            right,
            self.pinned and { "pin", "dic_sticked_ok", "dic_sticked_ok_inv" }
                or { "pin", "dic_sticked", "dic_sticked_inv" }
        )
    end
    table.insert(right, { "more", "more", "more_inv" })
    local x = self.exit_line.x - gap - #right * icon - (#right - 1) * gap
    self.right_x = x
    for _index, r in ipairs(right) do
        self:addButton(r[1], r[2], r[3], x)
        x = x + icon + gap
    end
    -- The word, bold, from the left. The firmware's pencil after it (and a tap on the word)
    -- opens its list of the dictionary's lexemes, which KOReader's dictionaries can't give:
    -- left out
    self.word_face = Theme.face("body_large", true)
    self.word_x = fd(40)
    self.word_w =
        math.min(self.right_x - self.word_x - gap, Draw.textWidth(self.word or "", self.word_face))
    self.word_rect =
        Geom:new { x = self.word_x, y = self.header.y, w = self.word_w, h = self.header.h }
end

-- Font size: −, the slider, +, the size, and done (Dictionary.qml's fontScrollerPanel, a
-- ScrollerSubmitPanel: − dp(16) in, the size pixelsFromDesign(90) wide and 20 short of the line)
function DictPanel:layoutFontHeader()
    local icon = Theme.icon_size
    self:addExit("font_done", "done", "done_inv")
    self.value_face = Theme.face("body")
    local value_w = fd(90)
    local left = dp(16)
    local right = self.exit_line.x - fd(20)
    self:addButton("font_minus", "minus", "minus_inv", left)
    local plus_x = right - value_w - icon
    self:addButton("font_plus", "plus", "plus_inv", plus_x)
    self.value_rect =
        Geom:new { x = plus_x + icon, y = self.header.y, w = value_w, h = self.header.h }
    local slider =
        Slider:new { pointer = "fw2_slider_icon", dot = dp(5), thin = dp(1.6), rect = Geom:new {} }
    local pointer_h = slider.pointer_size.h
    local slider_x = left + icon
    slider.rect = Geom:new {
        x = slider_x,
        y = self.header.y + math.floor((self.header.h - pointer_h) / 2),
        w = plus_x - slider_x,
        h = pointer_h,
    }
    self.slider = slider
end

function DictPanel:setFontMode(on)
    self.font_mode = on or nil
    self:relayoutHeader()
    self:redraw(self.header)
end

function DictPanel:setFont(points)
    points = math.max(DictPanel.FONT_MIN, math.min(DictPanel.FONT_MAX, math.floor(points + 0.5)))
    if points == self.font_pt then return end
    self.font_pt = points
    Options.setDictFontPt(points)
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
    local result = self:result()
    local content_w = self.body.w - 2 * self.pad_h
    local face = Theme.facePoints(self.font_pt)
    local widget, h
    if not result then
        -- The firmware's message, dp(40) down, centred
        widget = TextBoxWidget:new {
            text = _("No results found"),
            face = face,
            width = content_w,
            alignment = "center",
        }
        h = widget:getSize().h + dp(40)
    elseif result.is_html then
        local tall = 20 * self.body.h
        widget = HtmlBoxWidget:new { dimen = Geom:new { w = content_w, h = tall } }
        local css = DictQuickLookup.getHtmlDictionaryCss { css = result.css }
        widget:setContent(
            result.definition,
            css,
            Theme.pointsToPixels(self.font_pt),
            nil,
            nil,
            result.dictionary_resource_directory
        )
        h = widget:getSinglePageHeight() or tall
        widget.dimen.h = math.max(1, h)
    else
        widget = TextBoxWidget:new {
            text = result.definition or "",
            face = face,
            width = content_w,
            line_height = DEF_LINE,
        }
        h = widget:getSize().h
    end
    local bb = Draw.buffer(content_w, math.max(1, h), Screen.bb)
    bb:fill(Blitbuffer.COLOR_WHITE)
    widget:paintTo(bb, 0, result and 0 or dp(40))
    widget:free()
    self.content = bb
end

function DictPanel:region()
    local r = self.panel:combine(self.fade)
    for _index, box in ipairs(self.boxes or {}) do
        r = r:combine(Geom:new { x = box.x, y = box.y, w = box.w, h = box.h + self.bar_h })
    end
    return r
end

function DictPanel:paintButtons(bb)
    for _index, button in ipairs(self.buttons) do
        if self.pressed == button and button.pressed == button.icon then
            Draw.iconInverted(bb, button.icon, button.rect)
        else
            Draw.icon(bb, self.pressed == button and button.pressed or button.icon, button.rect)
        end
    end
end

function DictPanel:paintHeader(bb)
    if self.font_mode then
        Draw.text(
            bb,
            string.format("%dpt", math.floor(self.font_pt + 0.5)),
            self.value_face,
            self.value_rect
        )
        local f = (self.font_pt - DictPanel.FONT_MIN) / (DictPanel.FONT_MAX - DictPanel.FONT_MIN)
        self.slider:paintTo(bb, f)
    else
        Draw.text(bb, self.word or "", self.word_face, self.word_rect, "left")
    end
    self:paintButtons(bb)
end

function DictPanel:paintTo(bb)
    -- The word, underlined in the text
    for _index, box in ipairs(self.boxes or {}) do
        Draw.fill(bb, box.x, box.y + box.h, box.w, self.bar_h, Theme.BLACK)
    end
    -- The fade over the page beside it: lighter toward the panel (#20FFFFFF to #D0FFFFFF)
    local fade = self.fade
    for i = 0, fade.h - 1 do
        local t = (i + 0.5) / fade.h
        local alpha = (0x20 + (0xD0 - 0x20) * t) / 255
        local y = self.at_top and fade.y + fade.h - 1 - i or fade.y + i
        Draw.lighten(bb, fade.x, y, fade.w, 1, alpha)
    end
    local panel = self.panel
    Draw.fill(bb, panel.x, panel.y, panel.w, panel.h, Theme.WHITE)
    for _index, line in ipairs(self.lines) do
        Draw.fill(bb, line.x, line.y, line.w, line.h, Theme.BLACK)
    end
    local exit_line = self.exit_line
    Draw.fill(bb, exit_line.x, exit_line.y, exit_line.w, exit_line.h, Theme.BLACK)
    self:paintHeader(bb)
    local body = self.body
    local content = self.content
    if content then
        local top = self.pad_v - self.scroll.offset
        local src_y = math.max(0, -top)
        local dst_y = body.y + math.max(0, top)
        local h = math.min(content:getHeight() - src_y, body.y + body.h - dst_y)
        if h > 0 then
            Draw.blitFrom(bb, content, body.x + self.pad_h, dst_y, 0, src_y, content:getWidth(), h)
        end
    end
    self.scroll:paintBar(bb, body)
end

function DictPanel:show()
    UIManager:show(self, "ui", self:region())
end

function DictPanel:redrawArea()
    return self.panel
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
    if not self.font_mode then self:relayoutHeader() end
    self:redraw(self.header)
end

function DictPanel:onButton(button)
    local action = button.action
    if action == "exit" and not self.mode then
        self:onClose()
    elseif action == "font_done" then
        self:setFontMode(false)
    elseif action == "font_minus" then
        self:setFont(self.font_pt - 1)
    elseif action == "font_plus" then
        self:setFont(self.font_pt + 1)
    else
        self.on_action(action, button)
    end
end

-- A tap in the body: nothing here (the definitions to save toggle one)
function DictPanel:onBodyTap(pos) end -- luacheck: ignore

-- The tap's gesture is kept for on_page_tap, which takes it whole
function DictPanel:onTap(args, ges)
    self.tap_ges = ges
    return Overlay.onTap(self, args, ges)
end

-- What's left after the header's targets: a tap while a drag scrolls, a tap beside the panel
-- (the mode's page tap, or close), a tap in the body. Every tap is taken
function DictPanel:onTapElse(pos)
    if self.scroll.dragging then return true end
    if not pos:intersectWith(self.panel) then
        if self.on_page_tap then
            self.on_page_tap(self.tap_ges)
            return true
        end
        return self:onClose()
    end
    if pos:intersectWith(self.body) then self:onBodyTap(pos) end
    return true
end

function DictPanel:onHold(_args, ges)
    -- In dictionary mode a long press does nothing, as the firmware's
    if ges.pos:intersectWith(self.panel) or self.mode then return true end
    return self:onClose()
end

function DictPanel:onPan(_args, ges)
    if self.font_mode and (ges.start_pos or ges.pos):intersectWith(self.header) then
        self:setFont(
            DictPanel.FONT_MIN
                + self.slider:fractionAt(ges.pos.x) * (DictPanel.FONT_MAX - DictPanel.FONT_MIN)
        )
        return true
    end
    self.scroll:onPan(ges)
    return true
end

function DictPanel:onPanRelease()
    self.scroll:onPanRelease()
    return true
end

function DictPanel:onSwipe(_args, ges)
    if self.scroll:onSwipe(ges) then return true end
    if not ges.pos:intersectWith(self.panel) then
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
    if not self.font_mode then self:relayoutHeader() end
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
