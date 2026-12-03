--[[--
The firmware's Note mode (NotesModeView.qml, NotesColorModePanel.qml), from the menu's Note
button: a toolbar across the top of the page in place of the status bar, and the tool
chosen on it works on the page.

The toolbar (dp(57) high, a line along its top and bottom): marker, comment, eraser, camera
and the notes list, spread across from dp(21.33) in (dp(44.8) in landscape); then a line dp(45)
high, ? and ×. The chosen tool has a bar dp(3) thick and dp(67.2) wide (dp(84.26) in
landscape) under it, over the toolbar's bottom line. On colour screens the marker's icon
has an arrow and a dot of the marker's colour (dp(16), dp(11.73) in and dp(7.46) down); a
tap on the marker while it's chosen opens the colour popup (colordialog.lua) and the arrow
turns up while it's open. The colour is the selection popup's, shared, as the firmware's
marker colour is.

The firmware's pencil has no equivalent in KOReader and is left out, as it leaves out the
pencil and eraser on devices without a pen; the eraser stays, for marks.

On the page, as the firmware's (found on the device): no dragging out a selection, only
taps (and long presses, the same):
- marker: a tap on a word marks it in the marker's colour;
- comment: a tap on a word opens the comment dialog for it, saved as a mark with its
  comment;
- with either, a tap on a mark opens the firmware's popup menu (NotesModeMenu.qml): Edit
  (books KOReader lays out itself), Comment or View comment, Clean (removes the mark);
  Edit shows the mark's handles to drag, with × ✓ and comment (noteedit.lua);
- eraser: a tap, or a drag across the page, removes the marks it touched when the finger
  lifts; marks with a note (a comment, a dictionary note, a commented screenshot) after the
  firmware's question (NoteMode:erase). Swipes then don't turn pages;
- camera: a press and drag, or a tap, makes the screenshot area (snapshot.lua), its corners
  and inside dragged to change it, with × ✓; ✓ saves it as a screenshot note
  (snapnote.lua). A screenshot's Edit screenshot (snappreview.lua) brings its own area up
  again (editSnapshot): ✓ then takes it again for that note, × leaves it as it was. While it's up the page is still (the last
  picture of it again, as under Edit's handles) and it takes every touch on the page; a
  change of tool, a page turn or leaving the mode drops it. A2 while it's dragged.
Swipes (but not with the eraser) and the page keys turn pages, and the way back (jumpback.lua) answers its taps as on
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
local RenderImage = require("ui/renderimage")
local UIManager = require("ui/uimanager")
local Screen = Device.screen
local ffi = require("ffi")
require("ffi/posix_h") -- memcmp
local _ = require("gettext")
local T = require("ffi/util").template
local util = require("util")

local logger = require("logger")

local A2 = require("pbui/a2")
local Annotations = require("pbui/annotations")
local Choice = require("pbui/choice")
local ColorDialog = require("pbui/colordialog")
local Draw = require("pbui/draw")
local Icons = require("pbui/icons")
local JumpBack = require("pbui/jumpback")
local NoteHelp = require("pbui/notehelp")
local NoteDialogs = require("pbui/notedialogs")
local NoteIcons = require("pbui/noteicons")
local NoteKinds = require("pbui/notekinds")
local Overlay = require("pbui/overlay")
local PbMessage = require("pbui/pbmessage")
local SnapNote = require("pbui/snapnote")
local Snapshot = require("pbui/snapshot")
local Theme = require("pbui/theme")

local dp = Theme.dp

local NoteMode = Overlay:extend{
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

--- Enters the mode (or gives it, if it's on). args: open_contents (by default the
--- reader's, ui.pbui_open_contents), quiet (no help on entering).
function NoteMode.enter(ui, args)
    args = args or {}
    if ui.pbui_note_mode then return ui.pbui_note_mode end
    local m = NoteMode:new{ ui = ui, open_contents = args.open_contents or ui.pbui_open_contents }
    ui.pbui_note_mode = m
    NoteMode.hookView(ui)
    m:show()
    if not args.quiet and G_reader_settings:nilOrTrue(HELP_SETTING) then m:showHelp() end
    return m
end

function NoteMode.exit(ui)
    local m = ui.pbui_note_mode
    if m then m:onClose() end
end

function NoteMode:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    -- The marker's colour dot gets InkView's colour boost
    self.dithered = true
    self.tool = "marker"
    self:listen{ "tap", "hold", "hold_pan", "hold_release", "swipe", "pan", "pan_release" }
    self:keys{ Close = "Back", NextPage = "PgFwd", PrevPage = "PgBack" }
    self:layout()
end

-- The page, smaller -----------------------------------------------------------------------

--- ReaderView's paintTo, once: the page scaled while the mode is on
function NoteMode.hookView(ui)
    local view = ui.view
    if not view or view.pbui_note_paint then return end
    local own = view.paintTo
    view.pbui_note_paint = own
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
    local buf, scaled = self.last_buf, self.scaled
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
        -- Most repaints don't change the page (a menu or dialog closing over it): the last
        -- scaled picture, if it's the same, saves scaling it again
        if not (scaled and last and last:getWidth() == sw and last:getHeight() == sh
                and last:getType() == buf:getType() and samePixels(buf, last)) then
            if scaled then scaled:free() end
            scaled = RenderImage:scaleBlitBuffer(buf:viewport(0, 0, sw, p.area_h), p.w, p.h, false)
            self.scaled = scaled
            self.scales = (self.scales or 0) + 1
        end
    end
    -- Beside the smaller page, the page's background; then the page, and the counter's strip
    Draw.fill(bb, x, y + p.y, p.x, p.h, Theme.WHITE)
    Draw.fill(bb, x + p.x + p.w, y + p.y, sw - p.x - p.w, p.h, Theme.WHITE)
    Draw.copyRaw(bb, scaled, x + p.x, y + p.y, 0, 0, p.w, p.h)
    Draw.copyRaw(bb, buf, x, y + p.area_h, 0, p.area_h, sw, sh - p.area_h)
    -- The notes' icons at the screen's edge, not made smaller (noteicons.lua)
    NoteIcons.paint(self.ui, bb, x, y, function(b) return self:toScreen(b) end)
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
        { id = "camera", icon = "camera", pressed = "camera_inv" },
        { id = "list", icon = "list_menu", pressed = "list_menu_inv" },
    }
    local widths = 0
    for _, t in ipairs(tools) do
        t.size = Icons.size(t.icon or "marker_arrow_down")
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
        Draw.circle(bb, m.x + dp(11.73) + r, m.y + dp(7.46) + r, r, hl and hl:getHighlightColor(color, nil, true) or Theme.GREY)
    end
    -- The chosen tool's bar, over the bottom line
    local t = self:button(self.tool).rect
    Draw.fill(bb, t.x + math.floor((t.w - self.select_w) / 2), bar.y + bar.h - self.select_h + dp(1),
              self.select_w, self.select_h, Theme.BLACK)
    -- The screenshot area, over the page; × or ✓ pressed as self.pressed
    if self.snapshot then
        local pressed = self.pressed
        self.snapshot:paint(bb, type(pressed) == "string" and pressed:match("^snap_(.*)") or nil)
    end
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
    self:dropSnapshot()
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
    self:dropSnapshot()
    self:freePage()
    self.dimen = Geom:new{ x = 0, y = 0, w = dimen and dimen.w or Screen:getWidth(), h = dimen and dimen.h or Screen:getHeight() }
    self:layout()
    UIManager:setDirty(self, "ui")
end

-- The pressed look, drawn fast, then the action
function NoteMode:pressButton(b, action)
    return self:press(b, b.rect, function()
        self:refreshBar("fast")
        if not self.closed then action() end
    end)
end

function NoteMode:choose(tool)
    if tool ~= self.tool then
        self:dropSnapshot()
        self.erasing = nil
    end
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
        colors = Annotations.COLORS,
        current = hl.view.highlight.saved_color,
        paint_color = function(name) return hl:getHighlightColor(name, nil, true) end,
        on_close = function(color)
            self.color_dialog = nil
            if color then Annotations.rememberColor(hl, color) end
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
                    return self:pressButton(b, function() self:chooseColor() end)
                end
                return self:pressButton(b, function() self:choose("marker") end)
            elseif b.id == "comment" or b.id == "eraser" or b.id == "camera" then
                return self:pressButton(b, function() self:choose(b.id) end)
            elseif b.id == "list" then
                return self:pressButton(b, function()
                    self:dropSnapshot()
                    if self.open_contents then self.open_contents("notes") end
                end)
            elseif b.id == "help" then
                return self:pressButton(b, function() self:showHelp() end)
            elseif b.id == "close" then
                return self:pressButton(b, function() self:onClose() end)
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
    local held = hl:onHold(nil, ges)
    -- The hold starts KOReader's long-press timer, which would show its long-press icon a
    -- moment later: note mode's taps have no long press, and its release never reaches
    -- KOReader to stop it
    hl:_resetHoldTimer(true)
    if held and hl.selected_text and hl.selected_text.pos0 then
        UIManager:setDirty(hl.dialog, "ui")
        return true
    end
    hl:clear()
    return false
end

function NoteMode:markWord(ges)
    local hl = self.ui.highlight
    if not selectWord(hl, ges) then return end
    Annotations.saveSelection(hl, hl.selected_text, { color = hl.view.highlight.saved_color })
end

function NoteMode:commentWord(ges)
    local hl = self.ui.highlight
    if not selectWord(hl, ges) then return end
    NoteDialogs.newComment(hl, hl.selected_text, {
        color = hl.view.highlight.saved_color,
        on_saved = function() self:refreshBar() end,
        on_cancel = function()
            hl:clear()
            UIManager:setDirty(hl.dialog, "ui")
        end,
    })
end

-- Edit's handles where the page shows the mark; the page not drawn again under them
function NoteMode:editArgs()
    return {
        to_screen = function(b) return self:toScreen(b) end,
        to_page = function(p) return self:toPage(p) end,
        on_open = function() self.frozen = true end,
        on_close = function() self.frozen = false end,
    }
end

--- Edit: the mark's handles, then × ✓ or comment
function NoteMode:editMark(item)
    NoteIcons.editBorders(self.ui, item, self:editArgs())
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
    -- View comment shows it (DELETE | EDIT), as the margin icon's tap does: the firmware's
    -- menu has Edit (the borders) and View comment apart
    if item.note and item.note ~= "" then
        add(_("View comment"), "comment", function() NoteKinds.view(hl, item) end)
    else
        add(_("Comment"), "comment", function() NoteKinds.edit(hl, item) end)
    end
    if NoteKinds.deletable(item) then
        add(_("Clean"), "eraser", function() Annotations.delete(hl, item) end)
    end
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
    if self.tool == "eraser" then return self:erase({ ges.pos }) end
    local index = Annotations.highlightAtScreen(hl, ges.pos)
    if index then return self:markMenu(index) end
    if self.tool == "marker" then
        self:markWord(ges)
    else
        self:commentWord(ges)
    end
end

function NoteMode:onTap(_, ges)
    if ges.pos:intersectWith(self.bar) then return self:onBarTap(ges.pos) end
    -- The screenshot area takes every touch on the page (AdjustableRegion's MouseArea)
    if self.snapshot then return self:snapTap(ges.pos) end
    -- The way back's buttons (jumpback.lua), at the bottom left in the page counter's strip,
    -- which isn't made smaller: as on the page
    if JumpBack.onTap(self.ui, ges) then return true end
    if NoteIcons.onTap(self.ui, ges) then return true end
    if self.tool == "camera" then return self:snapTap(ges.pos) end
    self:onPageTap(ges)
    return true
end

-- A long press does what a tap does (the firmware's onPressAndHold); with the camera, it
-- picks up the area or starts one, then follows the finger
function NoteMode:onHold(_, ges)
    if ges.pos:intersectWith(self.bar) then return true end
    if self.snapshot then return self:snapPress(ges.pos) end
    if NoteIcons.onHold(self.ui, ges, self:editArgs()) then return true end
    if self.tool == "camera" then return self:snapPress(ges.pos) end
    self:onPageTap(ges)
    return true
end

function NoteMode:onHoldPan(_, ges)
    if self.snapshot and self.snapshot.drag then self:snapMove(ges.pos) end
    return true
end

function NoteMode:onHoldRelease(_, ges)
    if self.snapshot and self.snapshot.drag then self:snapDrop(ges and ges.pos) end
    return true
end

function NoteMode:onPan(_, ges)
    if self.tool == "eraser" and not self.snapshot then return self:erasePan(ges) end
    local snap = self.snapshot
    if not (snap and snap.drag) then
        if not (snap or self.tool == "camera") then return true end
        local start = ges.start_pos or ges.pos
        if start:intersectWith(self.bar) then return true end
        self:snapPress(start)
        snap = self.snapshot
        if not (snap and snap.drag) then return true end
    end
    self:snapMove(ges.pos)
    return true
end

function NoteMode:onPanRelease(_, ges)
    if self.erasing then return self:eraseLift(ges) end
    if self.snapshot and self.snapshot.drag then self:snapDrop(ges and ges.pos) end
    return true
end

-- Swipes turn pages, as on the page; with the screenshot area up, a quick drag of it
function NoteMode:onSwipe(_, ges)
    if ges.pos:intersectWith(self.bar) then return true end
    local snap = self.snapshot
    if snap then
        -- A drag that ends while the finger still moves ends in a swipe, not a release:
        -- the area let go at its end (else it stays dragged, its × ✓ hidden)
        if snap.drag then
            self:snapDrop(ges.end_pos)
            return true
        end
        self:snapPress(ges.pos)
        if snap.drag and ges.end_pos then
            self:snapMove(ges.end_pos)
            self:snapDrop()
        end
        return true
    end
    -- The eraser drawn quickly across: what pans there were, else its start, then its end
    -- (the line between followed); a drag may end in a swipe rather than a release
    if self.tool == "eraser" then
        local points = self.erasing
        self.erasing = nil
        if not points and ges.pos.y < self.page.area_h then points = { self:toPage(ges.pos) } end
        if points then
            if ges.end_pos then table.insert(points, self:toPage(ges.end_pos)) end
            self:erase(points)
        end
        return true
    end
    self.ui:handleEvent(Event:new("Gesture", ges))
    return true
end

-- The eraser ----------------------------------------------------------------------------
-- As the firmware's (PenBridge; the Eraser plan's answers): a tap, or a drag across the
-- page (no trail drawn), acts when the finger lifts, on every highlight it touched (where
-- several overlap, each). Plain marks go at once; notes (a comment, a dictionary note, a
-- screenshot with a comment: NoteKinds.hasNote) are asked about in one question, never
-- skipped (it keeps a note from going by accident): one quoted, "This note contains the
-- comment "…" Delete comment?" (cut to 50 characters and "..."), more "Delete comments:
-- n?"; YES deletes each entirely (a screenshot with its files), NO leaves them. Margin
-- icons and a screenshot with no comment (nothing marked) aren't touched.

local QUOTE_CHARS = 50

-- A note's text quoted as the firmware's question quotes it: line breaks kept, cut at 50
-- characters
local function quote(text)
    local chars = util.splitToChars(text or "")
    if #chars <= QUOTE_CHARS then return text or "" end
    return table.concat(chars, "", 1, QUOTE_CHARS) .. "..."
end

function NoteMode:erasePan(ges)
    if not self.erasing then
        local start = ges.start_pos or ges.pos
        if start:intersectWith(self.bar) or start.y >= self.page.area_h then return true end
        self.erasing = { self:toPage(start) }
    end
    table.insert(self.erasing, self:toPage(ges.pos))
    return true
end

function NoteMode:eraseLift(ges)
    local points = self.erasing
    self.erasing = nil
    if ges and ges.pos then table.insert(points, self:toPage(ges.pos)) end
    self:erase(points)
    return true
end

--- Erases what the path (points on the page as KOReader draws it) touched: plain marks at
--- once, notes after the firmware's question
function NoteMode:erase(points)
    local hl = self.ui.highlight
    local notes = {}
    for _, item in ipairs(Annotations.highlightsAt(hl, points)) do
        if NoteKinds.hasNote(item) then
            table.insert(notes, item)
        else
            NoteKinds.delete(hl, item)
        end
    end
    UIManager:setDirty(self.ui, "ui")
    if #notes == 0 then return true end
    local text
    if #notes == 1 then
        text = T(_('This note contains the comment "%1"'), quote(notes[1].note)) .. " " .. _("Delete comment?")
    else
        text = T(_("Delete comments: %1?"), #notes)
    end
    PbMessage.question{
        text = text,
        on_yes = function()
            for _, item in ipairs(notes) do
                if Annotations.indexOf(hl, item) then NoteKinds.delete(hl, item) end
            end
            UIManager:setDirty(self.ui, "ui")
        end,
    }
    return true
end

function NoteMode:onNextPage()
    self:dropSnapshot()
    self.ui:handleEvent(Event:new("GotoViewRel", 1))
    return true
end

function NoteMode:onPrevPage()
    self:dropSnapshot()
    self.ui:handleEvent(Event:new("GotoViewRel", -1))
    return true
end

-- The screenshot area -------------------------------------------------------------------

-- Seconds A2 stays on after the area is let go (AdjustableRegion's exit_a2_timer)
local SNAP_A2_EXIT = 0.75

-- The smaller page's box on the screen
function NoteMode:snapBounds()
    local p = self.page
    return Geom:new{ x = p.x, y = p.y, w = p.w, h = p.h }
end

-- Redraws what the area covered before and covers now, the page under it (still) included
function NoteMode:snapRefresh(before, mode)
    local after = self.snapshot and self.snapshot:extent()
    local r = before and after and before:combine(after) or before or after
    if not r then return end
    UIManager:setDirty(self.ui, function() return mode or "ui", r end)
end

--- The area dropped, if it's up, the page drawn as it is again (and also, a rect, with it).
function NoteMode:dropSnapshot(also)
    local snap = self.snapshot
    if not snap then return end
    local before = snap:extent()
    if also then before = before:combine(also) end
    self:snapA2Exit()
    self.snapshot = nil
    self.frozen = false
    if not self.closed then self:snapRefresh(before) end
end

-- A new area at pos, on the page; a tap's is let go at once, grown to its size
function NoteMode:snapNew(pos, tapped)
    if not pos:intersectWith(self:snapBounds()) then return end
    local snap = Snapshot.new(self:snapBounds())
    snap:start(pos)
    self.snapshot = snap
    -- The page stays as it is under the area: its last picture again at each move
    self.frozen = true
    if tapped then
        snap:drop()
        self:snapRefresh()
        return
    end
    self:snapA2Enter()
    self:snapRefresh(nil, "a2")
end

-- A press at pos: the area's corner or inside picked up, or a new area started there
function NoteMode:snapPress(pos)
    local snap = self.snapshot
    if not snap then
        self:snapNew(pos)
        return true
    end
    if snap.drag then return true end
    local what = snap:hit(pos)
    if what and what ~= "cancel" and what ~= "apply" then
        -- In A2, × ✓ gone in its first frame
        local before = snap:extent()
        snap:grab(what, pos)
        self:snapA2Enter()
        self:snapRefresh(before, "a2")
    end
    return true
end

function NoteMode:snapMove(pos)
    local snap = self.snapshot
    local before = snap:extent()
    snap:move(pos)
    self:snapRefresh(before, "a2")
end

function NoteMode:snapDrop(pos)
    local snap = self.snapshot
    if pos then snap:move(pos) end
    local before = snap:extent()
    snap:drop()
    if not A2.active() then return self:snapRefresh(before) end
    -- As the firmware: the area let go and × ✓ shown as one more A2 frame, then A2 left
    -- SNAP_A2_EXIT later (AdjustableRegion's exit_a2_timer), unless a drag starts again;
    -- leaving A2 redraws the screen properly, so no refresh of ours after it
    self:snapRefresh(before, "a2")
    self.snap_exit = function()
        self.snap_exit = nil
        A2.finish()
    end
    UIManager:scheduleIn(SNAP_A2_EXIT, self.snap_exit)
end

-- A2 for a drag of the area: still on if it was let go a moment ago
function NoteMode:snapA2Enter()
    if self.snap_exit then
        UIManager:unschedule(self.snap_exit)
        self.snap_exit = nil
    end
    A2.begin()
end

-- Out of A2 now, if a drag of the area left it on
function NoteMode:snapA2Exit()
    local snap = self.snapshot
    if self.snap_exit then
        UIManager:unschedule(self.snap_exit)
        self.snap_exit = nil
        A2.finish()
    elseif snap and snap.drag then
        A2.finish()
    end
end

-- A tap with the camera: × or ✓ on the area's box, or a new area there
function NoteMode:snapTap(pos)
    local snap = self.snapshot
    if not snap then
        self:snapNew(pos, true)
        return true
    end
    local what = snap:hit(pos)
    if what == "cancel" then
        return self:press("snap_cancel", snap:buttonRect("cancel"), function() self:dropSnapshot() end)
    elseif what == "apply" then
        return self:press("snap_apply", snap:buttonRect("apply"), function()
            local r = snap:rect()
            local p0 = self:toPage(r)
            local p1 = self:toPage(Geom:new{ x = r.x + r.w, y = r.y + r.h })
            -- Saved from the page as it is under the area, before it's drawn again; its
            -- margin icon (noteicons.lua) drawn with the page, at the screen's edge
            local area = Geom:new{ x = p0.x, y = p0.y, w = p1.x - p0.x, h = p1.y - p0.y }
            local saved
            if snap.editing then
                saved = self:applyEdit(snap.editing, area)
            else
                saved = self:applySnapshot(area)
            end
            self:dropSnapshot(saved and self:iconColumn())
            -- The firmware's notice (capture `snapmsg`), after something chosen: skippable
            if saved and not snap.editing then
                PbMessage.notice{ text = _("Snapshot of the selected area is saved."), skippable = true }
            end
        end)
    end
    return true
end

--- The page as KOReader draws it by day, at full size, in a buffer of its own (to free):
--- for a screenshot. In night mode the screen's page can't be used as it is: its page is
--- inverted but its coloured highlights aren't (highlightcolor.lua), so neither its
--- pixels nor their inverse are the page by day. So it's drawn again, unflagged, with
--- KOReader's night mode off for the draw (its highlights and images then drawn by day).
function NoteMode:dayPage()
    local view = self.ui.view
    local own = type(view.pbui_note_paint) == "function" and view.pbui_note_paint
    if not own then return end
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local buf = Draw.buffer(sw, sh, Screen.bb)
    Draw.fill(buf, 0, 0, sw, sh, Theme.WHITE)
    local night = Screen.night_mode
    Screen.night_mode = false
    local ok, err = pcall(own, view, buf, 0, 0)
    Screen.night_mode = night
    if not ok then
        buf:free()
        logger.warn("pbui: page not drawn for the screenshot", err)
        return
    end
    return buf
end

-- The page's height at the screen's left edge, where the notes' icons go (noteicons.lua)
function NoteMode:iconColumn()
    local size = Icons.size("reader_marks_notes_icons_snapshot")
    return Geom:new{ x = 0, y = self.page.y, w = size.w + 2 * dp(3), h = self.page.h }
end

--- Edit screenshot: the camera chosen and the note's area up again where it was on the
--- page, moved by as much as its word has if the text has reflowed since.
function NoteMode:editSnapshot(item)
    local s = item and item.pbui_snapshot
    if not s then return end
    self:choose("camera")
    local r = s.rect
    local rect = Geom:new{ x = r.x, y = r.y, w = r.w, h = r.h }
    local was = s.word and s.word.box
    local now = was and SnapNote.wordBox(self.ui, s.word)
    if now then
        rect.x = rect.x + now.x - was.x
        rect.y = rect.y + now.y - was.y
    end
    local snap = Snapshot.new(self:snapBounds())
    snap:setRect(self:toScreen(rect))
    snap.editing = item
    self.snapshot = snap
    self.frozen = true
    self:snapRefresh()
    return snap
end

--- ✓ on an edited screenshot's area: the note's screenshot taken again (snapnote.lua).
function NoteMode:applyEdit(item, area)
    local buf = self:dayPage()
    if not buf then return end
    local new = SnapNote.replace(self.ui, item, buf:viewport(0, 0, buf:getWidth(), self.page.area_h), area)
    buf:free()
    return new
end

--- ✓ on the screenshot area: area is its box on the page as KOReader draws it, saved as a
--- screenshot note (snapnote.lua) from the page by day at full size. The tool stays chosen.
function NoteMode:applySnapshot(area)
    local buf = self:dayPage()
    if not buf then return end
    local item = SnapNote.save(self.ui, buf:viewport(0, 0, buf:getWidth(), self.page.area_h), area)
    buf:free()
    return item
end

return NoteMode
