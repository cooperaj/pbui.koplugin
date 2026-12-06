--[[--
Note mode's camera (notemode.lua mixes it in: NoteModeSnap.into): the screenshot area
(snapshot.lua) on the smaller page, made by a press and drag or a tap, its corners and
inside dragged to change it, with × ✓; ✓ saves it as a screenshot note (snapnote.lua)
from the page by day at full size, × drops it. A screenshot's Edit screenshot
(snappreview.lua) brings its own area up again (editSnapshot): ✓ then takes it again for
that note, × leaves it as it was.

While it's up (self.snapshot) the page is still (self.frozen: the last picture of it
again) and it takes every touch on the page; A2 while it's dragged, as the firmware's
AdjustableRegion. A change of tool, a page turn or leaving the mode drops it
(dropSnapshot).

Uses note mode's page, toPage, toScreen, press, selectTool, closed and ui.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local logger = require("logger")
local Screen = Device.screen

local A2 = require("pbui/device/a2")
local Draw = require("pbui/base/draw")
local Icons = require("pbui/base/icons")
local Patch = require("pbui/base/patch")
local PbMessage = require("pbui/widgets/pbmessage")
local SnapNote = require("pbui/snap/snapnote")
local Snapshot = require("pbui/snap/snapshot")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local NoteModeSnap = {}

-- Seconds A2 stays on after the area is let go (AdjustableRegion's exit_a2_timer)
local SNAP_A2_EXIT = 0.75

-- The smaller page's box on the screen
function NoteModeSnap:snapBounds()
    local p = self.page
    return Geom:new { x = p.x, y = p.y, w = p.w, h = p.h }
end

-- Redraws what the area covered before and covers now, the page under it (still) included
function NoteModeSnap:snapRefresh(before, mode)
    local after = self.snapshot and self.snapshot:extent()
    local r = before and after and before:combine(after) or before or after
    if not r then return end
    UIManager:setDirty(self.ui, function()
        return mode or "ui", r
    end)
end

--- The area dropped, if it's up, the page drawn as it is again (and also, a rect, with it).
function NoteModeSnap:dropSnapshot(also)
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
function NoteModeSnap:snapNew(pos, tapped)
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
function NoteModeSnap:snapPress(pos)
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

function NoteModeSnap:snapMove(pos)
    local snap = self.snapshot
    local before = snap:extent()
    snap:move(pos)
    self:snapRefresh(before, "a2")
end

function NoteModeSnap:snapDrop(pos)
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
function NoteModeSnap:snapA2Enter()
    if self.snap_exit then
        UIManager:unschedule(self.snap_exit)
        self.snap_exit = nil
    end
    A2.begin()
end

-- Out of A2 now, if a drag of the area left it on
function NoteModeSnap:snapA2Exit()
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
function NoteModeSnap:snapTap(pos)
    local snap = self.snapshot
    if not snap then
        self:snapNew(pos, true)
        return true
    end
    local what = snap:hit(pos)
    if what == "cancel" then
        return self:press("snap_cancel", snap:buttonRect("cancel"), function()
            self:dropSnapshot()
        end)
    elseif what == "apply" then
        return self:press("snap_apply", snap:buttonRect("apply"), function()
            local rect = snap:rect()
            local top_left = self:toPage(rect)
            local bottom_right = self:toPage(Geom:new { x = rect.x + rect.w, y = rect.y + rect.h })
            -- Saved from the page as it is under the area, before it's drawn again; its
            -- margin icon (noteicons.lua) drawn with the page, at the screen's edge
            local area = Geom:new {
                x = top_left.x,
                y = top_left.y,
                w = bottom_right.x - top_left.x,
                h = bottom_right.y - top_left.y,
            }
            local saved
            if snap.editing then
                saved = self:applyEdit(snap.editing, area)
            else
                saved = self:applySnapshot(area)
            end
            self:dropSnapshot(saved and self:iconColumn())
            -- The firmware's notice (capture `snapmsg`), after something chosen: skippable
            if saved and not snap.editing then
                PbMessage.notice {
                    text = _("Snapshot of the selected area is saved."),
                    skippable = true,
                }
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
function NoteModeSnap:dayPage()
    local view = self.ui.view
    local paint = Patch.original(view, "paintTo", "note_mode")
    if not paint then return end
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    local buf = Draw.buffer(screen_w, screen_h, Screen.bb)
    Draw.fill(buf, 0, 0, screen_w, screen_h, Theme.WHITE)
    local night = Screen.night_mode
    Screen.night_mode = false
    local ok, err = pcall(paint, view, buf, 0, 0)
    Screen.night_mode = night
    if not ok then
        buf:free()
        logger.warn("pbui: page not drawn for the screenshot", err)
        return
    end
    return buf
end

-- The page's height at the screen's left edge, where the notes' icons go (noteicons.lua)
function NoteModeSnap:iconColumn()
    local size = Icons.size("reader_marks_notes_icons_snapshot")
    return Geom:new { x = 0, y = self.page.y, w = size.w + 2 * dp(3), h = self.page.h }
end

--- Edit screenshot: the camera chosen and the note's area up again where it was on the
--- page, moved by as much as its word has if the text has reflowed since.
function NoteModeSnap:editSnapshot(item)
    local snapshot = item and item.pbui_snapshot
    if not snapshot then return end
    self:selectTool("camera")
    local snapshot_rect = snapshot.rect
    local rect = Geom:new {
        x = snapshot_rect.x,
        y = snapshot_rect.y,
        w = snapshot_rect.w,
        h = snapshot_rect.h,
    }
    local was = snapshot.word and snapshot.word.box
    local now = was and SnapNote.wordBox(self.ui, snapshot.word)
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
function NoteModeSnap:applyEdit(item, area)
    local buf = self:dayPage()
    if not buf then return end
    local new =
        SnapNote.replace(self.ui, item, buf:viewport(0, 0, buf:getWidth(), self.page.area_h), area)
    buf:free()
    return new
end

--- ✓ on the screenshot area: area is its box on the page as KOReader draws it, saved as a
--- screenshot note (snapnote.lua) from the page by day at full size. The tool stays chosen.
function NoteModeSnap:applySnapshot(area)
    local buf = self:dayPage()
    if not buf then return end
    local item = SnapNote.save(self.ui, buf:viewport(0, 0, buf:getWidth(), self.page.area_h), area)
    buf:free()
    return item
end

--- Gives NoteMode these methods
function NoteModeSnap.into(class)
    for name, fn in pairs(NoteModeSnap) do
        if name ~= "into" then class[name] = fn end
    end
    return class
end

return NoteModeSnap
