--[[--
Note mode's help (NotesModeHelp.qml), "Creating notes": shown on entering the mode until
"Do not show" is ticked, and from the toolbar's ?. The page under the toolbar faded
(#80FFFFFF); centred, a dialog dp(454) wide with the firmware's border: dp(18) down, the
title in BodyBold dp(9) in with × (dp(34) wide) at the right; a line; then a row for each
tool, at least dp(54) high, its icon dp(9) in and its text in BodyS dp(5) after it, lines
between; then a line across the dialog and, centred, "Do not show" with its box (only while
the help still shows on entering). Its text and lines sit dp(19) in from the border.

Only × closes it; the box ticks and unticks, and takes effect at once.

The rows are the stock ones for the tools the plugin has: the marker, comment, the eraser
(its text without pencil lines) and the notes list. The firmware's screenshot and pencil
rows are left out with those tools.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local _ = require("gettext")

local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local Theme = require("pbui/theme")

local dp = Theme.dp

local NoteHelp = InputContainer:extend{
    name = "pbui_note_help",
    -- Where the fade starts (under the toolbar)
    fade_top = 0,
    -- Shows "Do not show", unticked
    show_checkbox = true,
    -- Called with the box's state each time it's ticked or unticked
    on_check = nil,
    on_close = nil,
}

local function rows()
    local marker = Device:hasColorScreen() and _("Mark text with the color marker.") or _("Mark text with the marker.")
    return {
        { icon = "marker", text = marker },
        { icon = "comment", text = _("Add comment") },
        { icon = "eraser", text = _("Eraser removes a marker completely; the text of the book will remain.") },
        { icon = "list_menu", text = _("All notes are saved in synopsis of the book.") },
    }
end

local function size(name)
    local w = Icons.widget(name)
    return w and w:getSize() or Geom:new{ w = Theme.icon_size, h = Theme.icon_size }
end

function NoteHelp:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.checked = false
    local border = dp(4.32)
    self.border = border
    local w = math.min(sw - dp(16), dp(454))
    local inset = dp(19)
    self.inset = inset
    local inner = w - 2 * inset
    local y = border + dp(18)
    -- The header: the title at its foot, × beside it
    local tf = Theme.face("body", true)
    self.title_face = tf
    local th = math.floor(tf.size * 1.4)
    local close = size("close")
    -- As high as the title; × stands up out of it, as the firmware's does
    local header_h = th
    self.close_rel = Geom:new{ x = w - inset - dp(34), y = y + header_h - dp(2) - close.h, w = dp(34), h = close.h }
    self.title_rel = Geom:new{ x = inset + dp(9), y = y + header_h - dp(6) - th,
                               w = self.close_rel.x - inset - dp(9), h = th }
    y = y + header_h
    self.lines = { { x = inset, y = y, w = inner } }
    y = y + 1
    self.rows = {}
    local face = Theme.face("body_small")
    for i, row in ipairs(rows()) do
        local icon = size(row.icon)
        local text_x = inset + dp(9) + icon.w + dp(5)
        local tb = TextBoxWidget:new{ text = row.text, face = face, width = w - inset - dp(5) - text_x }
        local h = math.max(tb:getSize().h, dp(54))
        table.insert(self.rows, { icon = row.icon, icon_rect = Geom:new{ x = inset + dp(9), y = y, w = icon.w, h = h },
                                  text = tb, text_x = text_x, text_y = y + math.floor((h - tb:getSize().h) / 2) })
        y = y + h
        if i < #rows() then
            table.insert(self.lines, { x = inset, y = y, w = inner })
            y = y + 1
        end
    end
    if self.show_checkbox then
        table.insert(self.lines, { x = border, y = y, w = w - 2 * border })
        y = y + 1
        self.check_rel = Geom:new{ x = border, y = y, w = w - 2 * border, h = dp(60) }
        y = y + dp(60)
    end
    y = y + border
    self.dialog = Geom:new{ x = math.floor((sw - w) / 2), y = math.floor((sh - y) / 2), w = w, h = y }
end

function NoteHelp:paintTo(bb)
    if not self.faded then
        Draw.lighten(bb, 0, self.fade_top, self.dimen.w, self.dimen.h - self.fade_top, 0.5)
        self.faded = true
    end
    local d, border = self.dialog, self.border
    local radius = math.floor(dp(5.3) + border / 2)
    bb:paintRoundedRect(d.x, d.y, d.w, d.h, Theme.BLACK, radius)
    bb:paintRoundedRect(d.x + border, d.y + border, d.w - 2 * border, d.h - 2 * border, Theme.WHITE, math.max(0, radius - border))
    local t = self.title_rel
    Draw.text(bb, _("Creating notes"), self.title_face, Geom:new{ x = d.x + t.x, y = d.y + t.y, w = t.w, h = t.h }, "left")
    local c = self.close_rel
    Draw.icon(bb, self.pressed == "close" and "close_inv" or "close", Geom:new{ x = d.x + c.x, y = d.y + c.y, w = c.w, h = c.h })
    for _, l in ipairs(self.lines) do
        Draw.fill(bb, d.x + l.x, d.y + l.y, l.w, 1, Theme.BLACK)
    end
    for _, row in ipairs(self.rows) do
        local r = row.icon_rect
        Draw.icon(bb, row.icon, Geom:new{ x = d.x + r.x, y = d.y + r.y, w = r.w, h = r.h })
        row.text:paintTo(bb, d.x + row.text_x, d.y + row.text_y)
    end
    if self.check_rel then
        local r = self.check_rel
        local box = size("checkbox_off")
        local face = Theme.face("body")
        local text = _("Do not show")
        local tw = Draw.textWidth(text, face)
        local gap = dp(12)
        local x = d.x + r.x + math.floor((r.w - box.w - gap - tw) / 2)
        Draw.icon(bb, self.checked and "checkbox_on" or "checkbox_off", Geom:new{ x = x, y = d.y + r.y, w = box.w, h = r.h })
        Draw.text(bb, text, face, Geom:new{ x = x + box.w + gap, y = d.y + r.y, w = tw, h = r.h }, "left")
    end
end

function NoteHelp:show()
    UIManager:show(self)
    UIManager:setDirty(self, "ui")
end

function NoteHelp:onClose()
    if self.closed then return true end
    self.closed = true
    UIManager:close(self, "ui")
    for _, row in ipairs(self.rows) do row.text:free() end
    if self.on_close then self.on_close() end
    return true
end

function NoteHelp:onTap(_, ges)
    local d = self.dialog
    local pos = ges.pos
    local function inside(r)
        return pos.x >= d.x + r.x and pos.x < d.x + r.x + r.w and pos.y >= d.y + r.y and pos.y < d.y + r.y + r.h
    end
    if self.check_rel and inside(self.check_rel) then
        self.checked = not self.checked
        if self.on_check then self.on_check(self.checked) end
        local r = self.check_rel
        UIManager:setDirty(self, "ui", Geom:new{ x = d.x + r.x, y = d.y + r.y, w = r.w, h = r.h })
        return true
    end
    -- × closes it, with room around it as the firmware's button has
    local c = self.close_rel
    if inside(Geom:new{ x = c.x - dp(10), y = c.y - dp(10), w = c.w + dp(20), h = c.h + dp(20) }) then
        return self:onClose()
    end
    return true
end

return NoteHelp
