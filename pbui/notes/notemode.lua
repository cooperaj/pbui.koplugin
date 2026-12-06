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
  (books KOReader lays out itself), Comment or View comment, Clean (removes the mark:
  NoteKinds.clean); Edit shows the mark's handles to drag, with × ✓ and comment (noteedit.lua);
- eraser: a tap, or a drag across the page, removes the marks it touched when the finger
  lifts; marks with a note after the firmware's question (notemodeerase.lua). Swipes then
  don't turn pages;
- camera: the screenshot area, ✓ saving it as a screenshot note; a screenshot's Edit
  screenshot brings its own area up again (notemodesnap.lua). While it's up the page is
  still and the area takes every touch on the page.
Swipes (but not with the eraser) and the page keys turn pages, and the way back
(jumpback.lua) answers its taps as on the page. The notes list opens the Contents screen's notes
tab; closing it comes back to the mode.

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

local Annotations = require("pbui/notes/annotations")
local Choice = require("pbui/widgets/choice")
local ColorDialog = require("pbui/widgets/colordialog")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local JumpBack = require("pbui/reader/jumpback")
local NoteDialogs = require("pbui/notes/notedialogs")
local NoteHelp = require("pbui/notes/notehelp")
local NoteIcons = require("pbui/notes/noteicons")
local NoteKinds = require("pbui/notes/notekinds")
local NoteModeErase = require("pbui/notes/notemodeerase")
local NoteModeSnap = require("pbui/notes/notemodesnap")
local Options = require("pbui/base/options")
local Overlay = require("pbui/base/overlay")
local Patch = require("pbui/base/patch")
local ReadingMode = require("pbui/base/readingmode")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local NoteMode = Overlay:extend {
    name = "pbui_note_mode",
    ui = nil,
    -- Opens the Contents screen on a tab
    open_contents = nil,
}

-- The camera and the eraser, each in a module of its own
NoteModeSnap.into(NoteMode)
NoteModeErase.into(NoteMode)

--- The mode's widget, while it's on
function NoteMode.state(ui)
    return ReadingMode.valueOf(ui, "note")
end

local hookView

--- Enters the mode (or gives it, if it's on). args: open_contents (by default the
--- reader's, ui.pbui.state.open_contents), quiet (no help on entering).
function NoteMode.enter(ui, args)
    args = args or {}
    local current = NoteMode.state(ui)
    if current then return current end
    local note_mode =
        NoteMode:new { ui = ui, open_contents = args.open_contents or ui.pbui.state.open_contents }
    -- Leaves dictionary mode, if it's on
    ReadingMode.start(ui, "note", note_mode, NoteMode.exit)
    hookView(ui)
    note_mode:show()
    if not args.quiet and Options.noteHelp() then note_mode:showHelp() end
    return note_mode
end

function NoteMode.exit(ui)
    local m = NoteMode.state(ui)
    if m then m:onClose() end
end

function NoteMode:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new { x = 0, y = 0, w = screen_w, h = screen_h }
    -- The marker's colour dot gets InkView's colour boost
    self.dithered = true
    self.tool = "marker"
    self:keys { Close = "Back", NextPage = "PgFwd", PrevPage = "PgBack" }
    self:layout()
    self:listen { "tap", "hold", "hold_pan", "hold_release", "swipe", "pan", "pan_release" }
end

-- The page, smaller -----------------------------------------------------------------------

--- ReaderView's paintTo, once: the page scaled while the mode is on
function hookView(ui)
    local view = ui.view
    if not view then return end
    Patch.wrap(view, "paintTo", function(original, v, bb, x, y)
        local m = NoteMode.state(ui)
        if not m then return original(v, bb, x, y) end
        return m:paintPage(original, v, bb, x, y)
    end, "note_mode")
end

-- The page's raw pixels the same in two buffers of one size and type
local function samePixels(a, b)
    return a:getInverse() == b:getInverse()
        and ffi.C.memcmp(a.data, b.data, a.stride * a:getHeight()) == 0
end

-- Whether buf is a buffer of like's size and type
local function sameShape(buf, like)
    return buf ~= nil
        and buf:getWidth() == like:getWidth()
        and buf:getHeight() == like:getHeight()
        and buf:getType() == like:getType()
end

-- buf if it's of like's size and type; else it's freed and a new one is made
local function reuseOrNew(buf, like)
    if sameShape(buf, like) then return buf end
    if buf then buf:free() end
    return Draw.buffer(like:getWidth(), like:getHeight(), like)
end

function NoteMode:paintPage(own, view, bb, x, y)
    local screen_w, screen_h = bb:getWidth(), bb:getHeight()
    local page = self.page
    local buf, scaled = self.last_buf, self.scaled
    -- Frozen (Edit's handles up: the page doesn't change under them), the last picture
    -- again, rather than drawing and scaling the page at every move of a handle
    local frozen = self.frozen
        and scaled
        and sameShape(buf, bb)
        and buf:getInverse() == bb:getInverse()
    if not frozen then
        -- Two buffers in turn: the page as drawn now, and as last drawn, to compare
        buf = reuseOrNew(self.page_buf, bb)
        local last = self.last_buf
        self.page_buf, self.last_buf = last, buf
        -- Flagged as the screen is, so KOReader draws into it exactly as onto the screen
        -- (in night mode its highlight colours allow for the inversion); copies between
        -- the two are then of the raw pixels
        buf:setInverse(bb:getInverse())
        Draw.fill(buf, 0, 0, screen_w, screen_h, Theme.WHITE)
        own(view, buf, 0, 0)
        self.draws = (self.draws or 0) + 1
        -- Most repaints don't change the page (a menu or dialog closing over it): the last
        -- scaled picture, if it's the same, saves scaling it again
        if not (scaled and sameShape(last, buf) and samePixels(buf, last)) then
            if scaled then scaled:free() end
            scaled = RenderImage:scaleBlitBuffer(
                buf:viewport(0, 0, screen_w, page.area_h),
                page.w,
                page.h,
                false
            )
            self.scaled = scaled
            self.scales = (self.scales or 0) + 1
        end
    end
    -- Beside the smaller page, the page's background; then the page, and the counter's strip
    Draw.fill(bb, x, y + page.y, page.x, page.h, Theme.WHITE)
    Draw.fill(bb, x + page.x + page.w, y + page.y, screen_w - page.x - page.w, page.h, Theme.WHITE)
    Draw.copyRaw(bb, scaled, x + page.x, y + page.y, 0, 0, page.w, page.h)
    Draw.copyRaw(bb, buf, x, y + page.area_h, 0, page.area_h, screen_w, screen_h - page.area_h)
    -- The notes' icons at the screen's edge, not made smaller (noteicons.lua)
    NoteIcons.paint(self.ui, bb, x, y, function(b)
        return self:toScreen(b)
    end)
end

--- The buffers the smaller page uses, freed
function NoteMode:freePage()
    for _index, k in ipairs { "page_buf", "last_buf", "scaled" } do
        if self[k] then self[k]:free() end
        self[k] = nil
    end
end

--- A point on the screen to where it is on the page as KOReader draws it
function NoteMode:toPage(pos)
    local page = self.page
    return Geom:new {
        x = math.floor((pos.x - page.x) / page.scale + 0.5),
        y = math.floor((pos.y - page.y) / page.scale + 0.5),
        w = 0,
        h = 0,
    }
end

--- A box on the page as KOReader draws it to where it shows
function NoteMode:toScreen(box)
    local p = self.page
    local x0, y0 = p.x + math.floor(box.x * p.scale + 0.5), p.y + math.floor(box.y * p.scale + 0.5)
    local x1 = p.x + math.floor((box.x + box.w) * p.scale + 0.5)
    local y1 = p.y + math.floor((box.y + box.h) * p.scale + 0.5)
    return Geom:new { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

-- A gesture at the same place on the page as KOReader draws it
function NoteMode:pageGesture(ges)
    local ges_copy = {}
    for k, val in pairs(ges) do
        ges_copy[k] = val
    end
    ges_copy.pos = self:toPage(ges.pos)
    return ges_copy
end

-- The toolbar ----------------------------------------------------------------------------

function NoteMode:markerIcon()
    if not Device:hasColorScreen() then return "marker", "marker_inv" end
    local icon = self.color_dialog and "marker_arrow_up" or "marker_arrow_down"
    return icon, icon
end

function NoteMode:layout()
    local screen_w, screen_h = self.dimen.w, self.dimen.h
    local portrait = screen_w < screen_h
    local h = dp(57)
    self.bar = Geom:new { x = 0, y = 0, w = screen_w, h = h }
    local small = portrait and dp(10.66) or dp(32)
    local large = portrait and dp(21.33) or dp(44.8)
    -- From the right: ×, ?, the line
    local close_w, help_w = dp(34), dp(50.13)
    local close = Geom:new { x = screen_w - small - close_w, y = 0, w = close_w, h = h }
    local help = Geom:new {
        x = close.x - (portrait and dp(15.46) or dp(25.06)) - help_w,
        y = 0,
        w = help_w,
        h = h,
    }
    self.vline =
        Geom:new { x = help.x - small - 1, y = math.floor((h - dp(45)) / 2), w = 1, h = dp(45) }
    -- The tools, spread out before the line
    local tools = {
        { id = "marker" },
        { id = "comment", icon = "comment", pressed = "comment_inv" },
        { id = "eraser", icon = "eraser", pressed = "eraser_inv" },
        { id = "camera", icon = "camera", pressed = "camera_inv" },
        { id = "list", icon = "list_menu", pressed = "list_menu_inv" },
    }
    local widths = 0
    for _index, t in ipairs(tools) do
        t.size = Icons.size(t.icon or "marker_arrow_down")
        widths = widths + t.size.w
    end
    local gap = (self.vline.x - widths - 2 * large) / (#tools - 1)
    local x = large
    self.buttons = {}
    for _index, tool in ipairs(tools) do
        tool.rect = Geom:new {
            x = math.floor(x),
            y = math.floor((h - tool.size.h) / 2),
            w = tool.size.w,
            h = tool.size.h,
        }
        x = x + tool.size.w + gap
        table.insert(self.buttons, tool)
    end
    table.insert(self.buttons, { id = "help", icon = "help", pressed = "help_inv", rect = help })
    table.insert(
        self.buttons,
        { id = "close", icon = "close", pressed = "close_inv", rect = close }
    )
    -- The page, smaller, under it (PageDecorator.qml's scale_value)
    local area_h = screen_h - Theme.pager_height - dp(19)
    local scale = 1 - h / area_h
    self.page = {
        scale = scale,
        area_h = area_h,
        x = math.floor((screen_w - screen_w * scale) / 2),
        y = h,
        w = math.floor(screen_w * scale),
        h = area_h - h,
    }
    self.select_w = portrait and dp(67.2) or dp(84.26)
    self.select_h = dp(3)
    self:layoutTargets()
end

-- What a tap takes on the toolbar, in the order they're tried: each button answers dp(8)
-- either side of its icon, across the toolbar's height. Everything else on the toolbar
-- takes the tap and does nothing, and the page's taps (the tools') come after, in onTapElse.
function NoteMode:layoutTargets()
    local actions = {
        marker = function()
            if self.tool == "marker" and Device:hasColorScreen() then return self:chooseColor() end
            self:selectTool("marker")
        end,
        list = function()
            self:dropSnapshot()
            if self.open_contents then self.open_contents("notes") end
        end,
        help = function()
            self:showHelp()
        end,
        close = function()
            self:onClose()
        end,
    }
    local bar, pad = self.bar, dp(8)
    self.targets = {}
    for _i, button in ipairs(self.buttons) do
        local button_rect = button.rect
        local run = actions[button.id]
            or function()
                self:selectTool(button.id)
            end
        table.insert(self.targets, {
            id = button,
            rect = button_rect,
            -- (Geom:intersectWith leaves a point's own pixel at the left edge out, so the
            -- rect starts a pixel before the first pixel it takes)
            hit = Geom:new {
                x = button_rect.x - pad - 1,
                y = bar.y,
                w = button_rect.w + 2 * pad + 1,
                h = bar.h,
            },
            -- The pressed look, drawn fast, then the action
            action = function()
                self:refreshBar("fast")
                if not self.closed then run() end
            end,
        })
    end
end

function NoteMode:button(id)
    for _index, b in ipairs(self.buttons) do
        if b.id == id then return b end
    end
end

function NoteMode:paintTo(bb)
    local bar = self.bar
    Draw.fill(bb, bar.x, bar.y, bar.w, bar.h, Theme.WHITE)
    Draw.fill(bb, bar.x, bar.y, bar.w, 1, Theme.BLACK)
    Draw.fill(bb, bar.x, bar.y + bar.h - 1, bar.w, 1, Theme.BLACK)
    for _index, button in ipairs(self.buttons) do
        local icon, pressed = button.icon, button.pressed
        if button.id == "marker" then
            icon, pressed = self:markerIcon()
        end
        Draw.icon(bb, self.pressed == button and pressed or icon, button.rect)
    end
    local vertical_line = self.vline
    Draw.fill(bb, vertical_line.x, vertical_line.y, vertical_line.w, vertical_line.h, Theme.BLACK)
    -- The marker's colour
    if Device:hasColorScreen() then
        local marker_rect = self:button("marker").rect
        local diameter = dp(16)
        local radius = math.floor(diameter / 2)
        local highlight = self.ui.highlight
        local color = highlight and highlight.view.highlight.saved_color or "yellow"
        Draw.circle(
            bb,
            marker_rect.x + dp(11.73) + radius,
            marker_rect.y + dp(7.46) + radius,
            radius,
            highlight and highlight:getHighlightColor(color, nil, true) or Theme.GREY
        )
    end
    -- The chosen tool's bar, over the bottom line
    local tool_rect = self:button(self.tool).rect
    Draw.fill(
        bb,
        tool_rect.x + math.floor((tool_rect.w - self.select_w) / 2),
        bar.y + bar.h - self.select_h + dp(1),
        self.select_w,
        self.select_h,
        Theme.BLACK
    )
    -- The screenshot area, over the page; × or ✓ pressed as self.pressed
    if self.snapshot then
        local pressed = self.pressed
        self.snapshot:paint(bb, type(pressed) == "string" and pressed:match("^snap_(.*)") or nil)
    end
end

function NoteMode:refreshBar(mode)
    local bar = self.bar
    UIManager:setDirty(self, function()
        return mode or "ui", Geom:new { x = 0, y = 0, w = bar.w, h = bar.h + dp(1) }
    end)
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
    if NoteMode.state(self.ui) == self then ReadingMode.clear(self.ui, "note") end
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
    self.dimen = Geom:new {
        x = 0,
        y = 0,
        w = dimen and dimen.w or Screen:getWidth(),
        h = dimen and dimen.h or Screen:getHeight(),
    }
    self:layout()
    UIManager:setDirty(self, "ui")
end

function NoteMode:selectTool(tool)
    if tool ~= self.tool then
        self:dropSnapshot()
        self.erasing = nil
    end
    self.tool = tool
    self:refreshBar()
end

function NoteMode:showHelp()
    NoteHelp:new({
        fade_top = self.bar.h,
        show_checkbox = Options.noteHelp(),
        on_check = function(checked)
            Options.setNoteHelp(not checked)
        end,
    }):show()
end

function NoteMode:chooseColor()
    local highlight = self.ui.highlight
    if not highlight then return end
    self.color_dialog = ColorDialog:new {
        anchor = self:button("marker").rect,
        colors = Annotations.COLORS,
        current = highlight.view.highlight.saved_color,
        paint_color = function(name)
            return highlight:getHighlightColor(name, nil, true)
        end,
        on_close = function(color)
            self.color_dialog = nil
            if color then Annotations.rememberColor(highlight, color) end
            self:refreshBar()
        end,
    }
    self.color_dialog:show()
    self:refreshBar()
end

-- The page -------------------------------------------------------------------------------

-- A word selected at a point (on the page as KOReader draws it), as KOReader's long press
-- selects one; false if there's none. KOReader's refresh is for where it would be at full
-- size, so the whole page is refreshed.
local function selectWord(highlight, ges)
    local held = highlight:onHold(nil, ges)
    -- The hold starts KOReader's long-press timer, which would show its long-press icon a
    -- moment later: note mode's taps have no long press, and its release never reaches
    -- KOReader to stop it
    highlight:_resetHoldTimer(true)
    if held and highlight.selected_text and highlight.selected_text.pos0 then
        UIManager:setDirty(highlight.dialog, "ui")
        return true
    end
    highlight:clear()
    return false
end

function NoteMode:markWord(ges)
    local highlight = self.ui.highlight
    if not selectWord(highlight, ges) then return end
    Annotations.saveSelection(
        highlight,
        highlight.selected_text,
        { color = highlight.view.highlight.saved_color }
    )
end

function NoteMode:commentWord(ges)
    local highlight = self.ui.highlight
    if not selectWord(highlight, ges) then return end
    NoteDialogs.newComment(highlight, highlight.selected_text, {
        color = highlight.view.highlight.saved_color,
        on_saved = function()
            self:refreshBar()
        end,
        on_cancel = function()
            highlight:clear()
            UIManager:setDirty(highlight.dialog, "ui")
        end,
    })
end

-- Edit's handles where the page shows the mark; the page not drawn again under them
function NoteMode:editArgs()
    return {
        to_screen = function(b)
            return self:toScreen(b)
        end,
        to_page = function(p)
            return self:toPage(p)
        end,
        on_open = function()
            self.frozen = true
        end,
        on_close = function()
            self.frozen = false
        end,
    }
end

--- Edit: the mark's handles, then × ✓ or comment
function NoteMode:editMark(item)
    NoteIcons.editBorders(self.ui, item, self:editArgs())
end

--- A tap on a mark with the marker or comment: the firmware's menu for it
--- (NotesModeMenu.qml), its own items rather than a kind's menu, each done as the note's
--- kind does it (notekinds.lua)
function NoteMode:markMenu(index)
    local highlight = self.ui.highlight
    local item = self.ui.annotation.annotations[index]
    if not item then return end
    local choices = {}
    local function add(text, icon, callback)
        table.insert(choices, { text = text, icon = icon, callback = callback })
    end
    if self.ui.rolling then
        add(_("Edit"), "marker", function()
            self:editMark(item)
        end)
    end
    -- View comment shows it (DELETE | EDIT), as the margin icon's tap does: the firmware's
    -- menu has Edit (the borders) and View comment apart. A commented screenshot's word
    -- has Comment, a new comment over it (NoteKinds.markComment)
    local args = {
        on_saved = function()
            self:refreshBar()
        end,
        on_cancel = function()
            UIManager:setDirty(highlight.dialog, "ui")
        end,
    }
    add(NoteKinds.markViews(item) and _("View comment") or _("Comment"), "comment", function()
        NoteKinds.markComment(highlight, item, args)
    end)
    add(_("Clean"), "eraser", function()
        NoteKinds.clean(highlight, item)
    end)
    -- The firmware's own compact menu, centred on the screen (NotesModeMenu.qml)
    Choice:new({ choices = choices, compact = true }):show()
end

function NoteMode:onPageTap(ges)
    local highlight = self.ui.highlight
    -- Only the page: not its counter's strip below
    if not highlight or ges.pos.y >= self.page.area_h then return end
    ges = self:pageGesture(ges)
    if self.tool == "eraser" then return self:erase { ges.pos } end
    local index = Annotations.highlightAtScreen(highlight, ges.pos)
    if index then return self:markMenu(index) end
    if self.tool == "marker" then
        self:markWord(ges)
    else
        self:commentWord(ges)
    end
end

-- The tap's gesture is kept for what the page takes of it, whole
function NoteMode:onTap(args, ges)
    self.tap_ges = ges
    return Overlay.onTap(self, args, ges)
end

-- What's left after the toolbar's buttons: the rest of the toolbar, then the page and the
-- tools on it
function NoteMode:onTapElse(pos)
    local ges = self.tap_ges
    if pos:intersectWith(self.bar) then return true end
    -- The screenshot area takes every touch on the page (AdjustableRegion's MouseArea)
    if self.snapshot then return self:snapTap(pos) end
    -- The way back's buttons (jumpback.lua), at the bottom left in the page counter's strip,
    -- which isn't made smaller: as on the page
    if JumpBack.onTap(self.ui, ges) then return true end
    if NoteIcons.onTap(self.ui, ges) then return true end
    if self.tool == "camera" then return self:snapTap(pos) end
    self:onPageTap(ges)
    return true
end

-- A long press does what a tap does (the firmware's onPressAndHold); with the camera, it
-- picks up the area or starts one, then follows the finger
function NoteMode:onHold(_args, ges)
    if ges.pos:intersectWith(self.bar) then return true end
    if self.snapshot then return self:snapPress(ges.pos) end
    if NoteIcons.onHold(self.ui, ges, self:editArgs()) then return true end
    if self.tool == "camera" then return self:snapPress(ges.pos) end
    self:onPageTap(ges)
    return true
end

function NoteMode:onHoldPan(_args, ges)
    if self.snapshot and self.snapshot.drag then self:snapMove(ges.pos) end
    return true
end

function NoteMode:onHoldRelease(_args, ges)
    if self.snapshot and self.snapshot.drag then self:snapDrop(ges and ges.pos) end
    return true
end

function NoteMode:onPan(_args, ges)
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

function NoteMode:onPanRelease(_args, ges)
    if self.erasing then return self:eraseLift(ges) end
    if self.snapshot and self.snapshot.drag then self:snapDrop(ges and ges.pos) end
    return true
end

-- Swipes turn pages, as on the page; with the screenshot area up, a quick drag of it
function NoteMode:onSwipe(_args, ges)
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

return NoteMode
