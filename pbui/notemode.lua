--[[--
The firmware's Note mode (NotesModeView.qml, NotesColorModePanel.qml), from the menu's Note
button: a toolbar across the top of the page in place of the status bar, and the tool
chosen on it works on the page.

The toolbar (dp(57) high, a line along its top and bottom): marker, comment, eraser and the
notes list, spread across from dp(21.33) in (dp(44.8) in landscape); then a line dp(45)
high, ? and ×. The chosen tool has a bar dp(3) thick and dp(67.2) wide (dp(84.26) in
landscape) under it, over the toolbar's bottom line. On colour screens the marker's icon
has an arrow and a dot of the marker's colour (dp(16), dp(11.73) in and dp(7.46) down); a
tap on the marker while it's chosen opens the colour popup (colordialog.lua) and the arrow
turns up while it's open. The colour is the selection popup's, shared, as the firmware's
marker colour is.

The firmware's pencil and screenshot have no equivalent in KOReader and are left out, as it
leaves out the pencil and eraser on devices without a pen; the eraser stays, for marks.

On the page, as the firmware's (found on the Era Color): no dragging out a selection, only
taps (and long presses, the same):
- marker: a tap on a word marks it in the marker's colour;
- comment: a tap on a word opens the comment dialog for it, saved as a mark with its
  comment;
- with either, a tap on a mark opens the firmware's popup menu (NotesModeMenu.qml): Edit
  (books KOReader lays out itself), Comment or View comment, Clean (removes the mark);
  Edit shows the mark's handles to drag, with × ✓ and comment (noteedit.lua);
- eraser: a tap on a mark removes it, without asking.
Swipes and the page keys turn pages, and the way back (jumpback.lua) answers its taps as on
the page. The notes list opens the Contents screen's notes tab; closing it comes back to the
mode.

So the toolbar covers none of the page, the page is shown smaller while the mode is on, as
the firmware's (PageDecorator.qml): the page above the page counter's strip (dp(42) and
dp(19)) scaled by 1 - toolbar / that height, under the toolbar and centred across; the
strip as it was. KOReader still draws the page at its size (into a buffer of the
plugin's), and the picture is scaled down (KOReader's RenderImage, MuPDF's scaling); taps
and the Edit handles are mapped between the two.

The help (notehelp.lua) shows on entering until its "Do not show" is ticked, and from ?.
Each time the mode is entered the marker is chosen. × or Back leaves it.
]]

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local ffi = require("ffi")
require("ffi/posix_h") -- memcmp
local logger = require("logger")
local time = require("ui/time")
local _ = require("gettext")

local Choice = require("pbui/choice")
local ColorDialog = require("pbui/colordialog")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local JumpBack = require("pbui/jumpback")
local NoteEdit = require("pbui/noteedit")
local NoteHelp = require("pbui/notehelp")
local Selection = require("pbui/selection")
local Theme = require("pbui/theme")

local dp = Theme.dp

local NoteMode = InputContainer:extend{
    name = "pbui_note_mode",
    ui = nil,
    -- Opens the Contents screen on a tab
    open_contents = nil,
}

local HELP_SETTING = "pbui_note_help"

--- The mode's widget, while it's on
function NoteMode.state(ui)
    return ui.pbui_note_mode
end

function NoteMode.enter(ui, args)
    if ui.pbui_note_mode then return ui.pbui_note_mode end
    local m = NoteMode:new{ ui = ui, open_contents = args and args.open_contents }
    ui.pbui_note_mode = m
    NoteMode.hookView(ui)
    m:show()
    if G_reader_settings:nilOrTrue(HELP_SETTING) then m:showHelp() end
    return m
end

function NoteMode.exit(ui)
    local m = ui.pbui_note_mode
    if m then m:onClose() end
end

function NoteMode:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    self.covers_fullscreen = false
    -- The marker's colour dot gets InkView's colour boost
    self.dithered = true
    self.tool = "marker"
    local range = self.dimen
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = range } },
        Hold = { GestureRange:new{ ges = "hold", range = range } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = range } },
        Swipe = { GestureRange:new{ ges = "swipe", range = range } },
        Pan = { GestureRange:new{ ges = "pan", range = range } },
        PanRelease = { GestureRange:new{ ges = "pan_release", range = range } },
    }
    if Device:hasKeys() then
        self.key_events = {
            Close = { { Device.input.group.Back } },
            NextPage = { { Device.input.group.PgFwd } },
            PrevPage = { { Device.input.group.PgBack } },
        }
    end
    self:layout()
end

-- The page, smaller -----------------------------------------------------------------------

--- ReaderView's paintTo, once: the page scaled while the mode is on
function NoteMode.hookView(ui)
    local view = ui.view
    if not view or view.pbui_note_paint then return end
    local own = view.paintTo
    view.pbui_note_paint = true
    view.paintTo = function(v, bb, x, y)
        local m = ui.pbui_note_mode
        if not m then return own(v, bb, x, y) end
        return m:paintPage(own, v, bb, x, y)
    end
end

-- The page's raw pixels the same in two buffers of one size and type
local function samePixels(a, b)
    return a:getInverse() == b:getInverse()
        and ffi.C.memcmp(a.data, b.data, a.stride * a:getHeight()) == 0
end

local function sized(buf, like)
    local w, h = like:getWidth(), like:getHeight()
    if buf and buf:getWidth() == w and buf:getHeight() == h and buf:getType() == like:getType() then
        return buf
    end
    if buf then buf:free() end
    return Draw.buffer(w, h, like)
end

function NoteMode:paintPage(own, v, bb, x, y)
    local sw, sh = bb:getWidth(), bb:getHeight()
    local p = self.page
    local start = time.now()
    local buf, scaled = self.last_buf, self.scaled
    local drawn, scaled_at = start, start
    -- Frozen (Edit's handles up: the page doesn't change under them), the last picture
    -- again, rather than drawing and scaling the page at every move of a handle
    local frozen = self.frozen and buf and scaled and buf:getWidth() == sw and buf:getHeight() == sh
        and buf:getType() == bb:getType() and buf:getInverse() == bb:getInverse()
    if not frozen then
        -- Two buffers in turn: the page as drawn now, and as last drawn, to compare
        buf = sized(self.page_buf, bb)
        local last = self.last_buf
        self.page_buf, self.last_buf = last, buf
        -- Flagged as the screen is, so KOReader draws into it exactly as onto the screen
        -- (in night mode its highlight colours allow for the inversion); copies between
        -- the two are then of the raw pixels
        buf:setInverse(bb:getInverse())
        Draw.fill(buf, 0, 0, sw, sh, Theme.WHITE)
        own(v, buf, 0, 0)
        self.draws = (self.draws or 0) + 1
        drawn = time.now()
        -- Most repaints don't change the page (a menu or dialog closing over it): the last
        -- scaled picture, if it's the same, saves scaling it again
        if not (scaled and last and last:getWidth() == sw and last:getHeight() == sh
                and last:getType() == buf:getType() and samePixels(buf, last)) then
            if scaled then scaled:free() end
            scaled = RenderImage:scaleBlitBuffer(buf:viewport(0, 0, sw, p.area_h), p.w, p.h, false)
            self.scaled = scaled
            self.scales = (self.scales or 0) + 1
        end
        scaled_at = time.now()
    end
    -- Beside the smaller page, the page's background; then the page, and the counter's strip
    Draw.fill(bb, x, y + p.y, p.x, p.h, Theme.WHITE)
    Draw.fill(bb, x + p.x + p.w, y + p.y, sw - p.x - p.w, p.h, Theme.WHITE)
    local filled = time.now()
    Draw.copyRaw(bb, scaled, x + p.x, y + p.y, 0, 0, p.w, p.h)
    local copied = time.now()
    Draw.copyRaw(bb, buf, x, y + p.area_h, 0, p.area_h, sw, sh - p.area_h)
    local ms = time.to_ms(time.since(start))
    if ms > 200 then
        logger.info("pbui slow: note mode's smaller page took", ms, "ms:", frozen and "frozen," or "",
            "drawing", time.to_ms(drawn - start), "scaling", time.to_ms(scaled_at - drawn),
            "filling", time.to_ms(filled - scaled_at), "copying page", time.to_ms(copied - filled),
            "copying strip", time.to_ms(time.since(copied)), "screen", bb:getType(), bb:getRotation(),
            "page", scaled:getType(), scaled:getRotation())
    end
end

--- The buffers the smaller page uses, freed
function NoteMode:freePage()
    for _, k in ipairs({ "page_buf", "last_buf", "scaled" }) do
        if self[k] then self[k]:free() end
        self[k] = nil
    end
end

--- A point on the screen to where it is on the page as KOReader draws it
function NoteMode:toPage(pos)
    local p = self.page
    return Geom:new{ x = math.floor((pos.x - p.x) / p.scale + 0.5), y = math.floor((pos.y - p.y) / p.scale + 0.5), w = 0, h = 0 }
end

--- A box on the page as KOReader draws it to where it shows
function NoteMode:toScreen(box)
    local p = self.page
    local x0, y0 = p.x + math.floor(box.x * p.scale + 0.5), p.y + math.floor(box.y * p.scale + 0.5)
    local x1 = p.x + math.floor((box.x + box.w) * p.scale + 0.5)
    local y1 = p.y + math.floor((box.y + box.h) * p.scale + 0.5)
    return Geom:new{ x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

-- A gesture at the same place on the page as KOReader draws it
function NoteMode:pageGesture(ges)
    local g = {}
    for k, val in pairs(ges) do g[k] = val end
    g.pos = self:toPage(ges.pos)
    return g
end

-- The toolbar ----------------------------------------------------------------------------

local function iconSize(name)
    local w = Icons.widget(name)
    return w and w:getSize() or Geom:new{ w = Theme.icon_size, h = Theme.icon_size }
end

function NoteMode:markerIcon()
    if not Device:hasColorScreen() then return "marker", "marker_inv" end
    local icon = self.color_dialog and "marker_arrow_up" or "marker_arrow_down"
    return icon, icon
end

function NoteMode:layout()
    local sw, sh = self.dimen.w, self.dimen.h
    local portrait = sw < sh
    local h = dp(57)
    self.bar = Geom:new{ x = 0, y = 0, w = sw, h = h }
    local small = portrait and dp(10.66) or dp(32)
    local large = portrait and dp(21.33) or dp(44.8)
    -- From the right: ×, ?, the line
    local close_w, help_w = dp(34), dp(50.13)
    local close = Geom:new{ x = sw - small - close_w, y = 0, w = close_w, h = h }
    local help = Geom:new{ x = close.x - (portrait and dp(15.46) or dp(25.06)) - help_w, y = 0, w = help_w, h = h }
    self.vline = Geom:new{ x = help.x - small - 1, y = math.floor((h - dp(45)) / 2), w = 1, h = dp(45) }
    -- The tools, spread out before the line
    local tools = {
        { id = "marker" },
        { id = "comment", icon = "comment", pressed = "comment_inv" },
        { id = "eraser", icon = "eraser", pressed = "eraser_inv" },
        { id = "list", icon = "list_menu", pressed = "list_menu_inv" },
    }
    local widths = 0
    for _, t in ipairs(tools) do
        t.size = iconSize(t.icon or "marker_arrow_down")
        widths = widths + t.size.w
    end
    local gap = (self.vline.x - widths - 2 * large) / (#tools - 1)
    local x = large
    self.buttons = {}
    for _, t in ipairs(tools) do
        t.rect = Geom:new{ x = math.floor(x), y = math.floor((h - t.size.h) / 2), w = t.size.w, h = t.size.h }
        x = x + t.size.w + gap
        table.insert(self.buttons, t)
    end
    table.insert(self.buttons, { id = "help", icon = "help", pressed = "help_inv", rect = help })
    table.insert(self.buttons, { id = "close", icon = "close", pressed = "close_inv", rect = close })
    -- The page, smaller, under it (PageDecorator.qml's scale_value)
    local area_h = sh - Theme.pager_height - dp(19)
    local scale = 1 - h / area_h
    self.page = { scale = scale, area_h = area_h, x = math.floor((sw - sw * scale) / 2), y = h,
                  w = math.floor(sw * scale), h = area_h - h }
    self.select_w = portrait and dp(67.2) or dp(84.26)
    self.select_h = dp(3)
end

function NoteMode:button(id)
    for _, b in ipairs(self.buttons) do
        if b.id == id then return b end
    end
end

function NoteMode:paintTo(bb)
    local bar = self.bar
    Draw.fill(bb, bar.x, bar.y, bar.w, bar.h, Theme.WHITE)
    Draw.fill(bb, bar.x, bar.y, bar.w, 1, Theme.BLACK)
    Draw.fill(bb, bar.x, bar.y + bar.h - 1, bar.w, 1, Theme.BLACK)
    for _, b in ipairs(self.buttons) do
        local icon, pressed = b.icon, b.pressed
        if b.id == "marker" then icon, pressed = self:markerIcon() end
        Draw.icon(bb, self.pressed == b and pressed or icon, b.rect)
    end
    local v = self.vline
    Draw.fill(bb, v.x, v.y, v.w, v.h, Theme.BLACK)
    -- The marker's colour
    if Device:hasColorScreen() then
        local m = self:button("marker").rect
        local d = dp(16)
        local r = math.floor(d / 2)
        local hl = self.ui.highlight
        local color = hl and hl.view.highlight.saved_color or "yellow"
        bb:paintCircle(m.x + dp(11.73) + r, m.y + dp(7.46) + r, r, hl and hl:getHighlightColor(color, nil, true) or Theme.GREY)
    end
    -- The chosen tool's bar, over the bottom line
    local t = self:button(self.tool).rect
    Draw.fill(bb, t.x + math.floor((t.w - self.select_w) / 2), bar.y + bar.h - self.select_h + dp(1),
              self.select_w, self.select_h, Theme.BLACK)
end

function NoteMode:refreshBar(mode)
    local bar = self.bar
    UIManager:setDirty(self, function() return mode or "ui", Geom:new{ x = 0, y = 0, w = bar.w, h = bar.h + dp(1) } end)
end

function NoteMode:show()
    UIManager:show(self, "ui", self.bar)
    -- The page, smaller
    UIManager:setDirty(self.ui, "ui")
end

function NoteMode:onClose()
    if self.closed then return true end
    self.closed = true
    if self.ui.pbui_note_mode == self then self.ui.pbui_note_mode = nil end
    if self.color_dialog then self.color_dialog:close() end
    if self.ui.highlight then self.ui.highlight:clear() end
    UIManager:close(self, "ui", self.bar)
    -- The page at its size again
    UIManager:setDirty(self.ui, "ui")
    self:freePage()
    return true
end

function NoteMode:onSetDimensions(dimen)
    -- The smaller page's size changes with the screen
    self:freePage()
    self.dimen = Geom:new{ x = 0, y = 0, w = dimen and dimen.w or Screen:getWidth(), h = dimen and dimen.h or Screen:getHeight() }
    self:layout()
    UIManager:setDirty(self, "ui")
end

-- The pressed look, drawn fast, then the action
function NoteMode:press(b, action)
    self.pressed = b
    UIManager:setDirty(self, function() return "fast", b.rect end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        self.pressed = nil
        self:refreshBar("fast")
        if not self.closed then action() end
    end)
    return true
end

function NoteMode:choose(tool)
    self.tool = tool
    self:refreshBar()
end

function NoteMode:showHelp()
    NoteHelp:new{
        fade_top = self.bar.h,
        show_checkbox = G_reader_settings:nilOrTrue(HELP_SETTING),
        on_check = function(checked) G_reader_settings:saveSetting(HELP_SETTING, not checked) end,
    }:show()
end

function NoteMode:chooseColor()
    local hl = self.ui.highlight
    if not hl then return end
    self.color_dialog = ColorDialog:new{
        anchor = self:button("marker").rect,
        colors = Selection.COLORS,
        current = hl.view.highlight.saved_color,
        paint_color = function(name) return hl:getHighlightColor(name, nil, true) end,
        on_close = function(color)
            self.color_dialog = nil
            if color then
                hl.view.highlight.saved_color = color
                G_reader_settings:saveSetting("highlight_color", color)
            end
            self:refreshBar()
        end,
    }
    self.color_dialog:show()
    self:refreshBar()
end

function NoteMode:onBarTap(pos)
    for _, b in ipairs(self.buttons) do
        -- Each button answers across the toolbar's height
        local r = b.rect
        if pos.x >= r.x - dp(8) and pos.x < r.x + r.w + dp(8) then
            if b.id == "marker" then
                if self.tool == "marker" and Device:hasColorScreen() then
                    return self:press(b, function() self:chooseColor() end)
                end
                return self:press(b, function() self:choose("marker") end)
            elseif b.id == "comment" or b.id == "eraser" then
                return self:press(b, function() self:choose(b.id) end)
            elseif b.id == "list" then
                return self:press(b, function()
                    if self.open_contents then self.open_contents("notes") end
                end)
            elseif b.id == "help" then
                return self:press(b, function() self:showHelp() end)
            elseif b.id == "close" then
                return self:press(b, function() self:onClose() end)
            end
        end
    end
    return true
end

-- The page -------------------------------------------------------------------------------

-- The page's area under the toolbar, for the mark's menu
function NoteMode:pageArea()
    return Geom:new{ x = 0, y = self.bar.h, w = self.dimen.w, h = self.dimen.h - self.bar.h }
end

-- A word selected at a point (on the page as KOReader draws it), as KOReader's long press
-- selects one; false if there's none. KOReader's refresh is for where it would be at full
-- size, so the whole page is refreshed.
local function selectWord(hl, ges)
    if hl:onHold(nil, ges) and hl.selected_text and hl.selected_text.pos0 then
        UIManager:setDirty(hl.dialog, "ui")
        return true
    end
    hl:clear()
    return false
end

function NoteMode:markWord(ges)
    local hl = self.ui.highlight
    if not selectWord(hl, ges) then return end
    hl.selected_text.color = hl.view.highlight.saved_color
    hl:saveHighlight(true)
    hl:clear()
end

function NoteMode:commentWord(ges)
    local hl = self.ui.highlight
    if not selectWord(hl, ges) then return end
    local sel = hl.selected_text
    Selection.commentDialog(hl, {
        color = hl.view.highlight.saved_color,
        highlighted_text = sel.text,
        on_save = function(text, chosen)
            sel.note = text
            sel.color = chosen
            hl.view.highlight.saved_color = chosen
            G_reader_settings:saveSetting("highlight_color", chosen)
            hl:saveHighlight(true)
            hl:clear()
            self:refreshBar()
        end,
        on_cancel = function()
            hl:clear()
            UIManager:setDirty(hl.dialog, "ui")
        end,
    })
end

--- Edit: the mark's handles, then × ✓ or comment
function NoteMode:editMark(item)
    local hl = self.ui.highlight
    local index = Selection.indexOf(hl, item)
    local boxes = index and Selection.highlightBoxes(hl, index)
    if not (boxes and #boxes > 0) then return end
    -- The handles go where the mark shows, on the smaller page
    local function shown(list)
        local out = {}
        for i, b in ipairs(list) do out[i] = self:toScreen(b) end
        return out
    end
    local pending
    -- The page doesn't change under the handles: not drawn again until they're gone
    self.frozen = true
    NoteEdit:new{
        on_close = function()
            self.frozen = false
        end,
        boxes = shown(boxes),
        on_drag = function(p0, p1)
            local new, new_boxes = Selection.textBetween(hl, self:toPage(p0), self:toPage(p1))
            if not new then return end
            pending = new
            return shown(new_boxes)
        end,
        on_action = function(action)
            if action ~= "cancel" and pending then
                item = Selection.moveHighlight(hl, item, pending)
            end
            if action == "comment" then Selection.editComment(hl, item) end
            UIManager:setDirty(hl.dialog, "ui")
        end,
    }:show()
end

--- A tap on a mark with the marker or comment: the firmware's menu for it
function NoteMode:markMenu(index)
    local hl = self.ui.highlight
    local item = self.ui.annotation.annotations[index]
    if not item then return end
    local choices, actions = {}, {}
    local function add(text, icon, action)
        table.insert(choices, { text = text, icon = icon })
        table.insert(actions, action)
    end
    if self.ui.rolling then
        add(_("Edit"), "marker", function() self:editMark(item) end)
    end
    if item.note and item.note ~= "" then
        add(_("View comment"), "comment", function() Selection.editComment(hl, item) end)
    else
        add(_("Comment"), "comment", function() Selection.editComment(hl, item) end)
    end
    add(_("Clean"), "eraser", function()
        local i = Selection.indexOf(hl, item)
        if i then hl:deleteHighlight(i) end
    end)
    Choice:new{
        choices = choices,
        area = self:pageArea(),
        on_choose = function(i) actions[i]() end,
    }:show()
end

function NoteMode:onPageTap(ges)
    local hl = self.ui.highlight
    -- Only the page: not its counter's strip below
    if not hl or ges.pos.y >= self.page.area_h then return end
    ges = self:pageGesture(ges)
    local index = Selection.highlightAtScreen(hl, ges.pos)
    if self.tool == "eraser" then
        if index then hl:deleteHighlight(index) end
        return
    end
    if index then return self:markMenu(index) end
    if self.tool == "marker" then
        self:markWord(ges)
    else
        self:commentWord(ges)
    end
end

local function inside(pos, r)
    return pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

function NoteMode:onTap(_, ges)
    if inside(ges.pos, self.bar) then return self:onBarTap(ges.pos) end
    -- The way back's buttons (jumpback.lua), at the bottom left in the page counter's strip,
    -- which isn't made smaller: as on the page
    if JumpBack.onTap(self.ui, ges) then return true end
    self:onPageTap(ges)
    return true
end

-- A long press does what a tap does (the firmware's onPressAndHold); its release, nothing
function NoteMode:onHold(_, ges)
    if inside(ges.pos, self.bar) then return true end
    self:onPageTap(ges)
    return true
end

function NoteMode:onHoldRelease() return true end
function NoteMode:onPan() return true end
function NoteMode:onPanRelease() return true end

-- Swipes turn pages, as on the page
function NoteMode:onSwipe(_, ges)
    if not inside(ges.pos, self.bar) then
        self.ui:handleEvent(Event:new("Gesture", ges))
    end
    return true
end

function NoteMode:onNextPage()
    self.ui:handleEvent(Event:new("GotoViewRel", 1))
    return true
end

function NoteMode:onPrevPage()
    self.ui:handleEvent(Event:new("GotoViewRel", -1))
    return true
end

return NoteMode
