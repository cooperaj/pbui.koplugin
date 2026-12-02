-- A screenshot note's preview (snappreview.lua): from a tap on its margin icon, reading and
-- in note mode; the dialog dp(59) in from either side, "Screenshot" and ×, the crop framed
-- and scaled down to fit (never up); Edit screenshot and the trash show pressed and close
-- nothing yet, nor does a tap beside it; add comment opens the comment dialog; × closes
-- it; it shows the crop again after the cache loses it.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Annotations = require("pbui/annotations")
    local NoteMode = require("pbui/notemode")
    local SnapNote = require("pbui/snapnote")
    local Theme = require("pbui/theme")
    local Screen = require("device").screen
    local function Screen_w() return Screen:getWidth() end
    local function Screen_h() return Screen:getHeight() end

    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(ui, {})
    d.wait(1)
    local function center(r) return r.x + r.w / 2, r.y + r.h / 2 end
    local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
    local function iconFor(item)
        for _, note in ipairs(ui.pbui_note_icons or {}) do
            if note.item == item then return note end
        end
    end
    local made = {}
    local function take(x0, y0, x1, y1)
        d.pan(x0, y0, x1, y1)
        d.tap(center(m.snapshot:buttonRect("apply")))
        d.wait(1)
        for _, a in ipairs(ui.annotation.annotations) do
            if a.pbui_snapshot and not made[a] then
                made[a] = true
                return a
            end
        end
    end

    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()
    -- A small area: shown at its size
    local small = take(b.x + 200, b.y + 600, b.x + 700, b.y + 800)
    -- A tall one: scaled down to fit
    local tall = take(b.x + 50, b.y + 20, b.x + b.w - 50, b.y + b.h - 20)

    -- In note mode, a tap on the small one's icon
    d.tap(center(iconFor(small).frame))
    d.wait(1)
    local p = top()
    d.check(p.name == "pbui_snap_preview" and p.item == small, "the preview, from note mode")
    local s = small.pbui_snapshot
    d.check(p.dialog.x == Theme.dp(59) and p.dialog.w == Screen_w() - 2 * Theme.dp(59), "dp(59) in from either side")
    d.check(p.image and p.image:getWidth() == s.rect.w and p.image:getHeight() == s.rect.h, "the small crop at its size")
    d.shot("snappreview-small")
    -- Its buttons: pressed, nothing closes; nor a tap beside the dialog
    for _, k in ipairs({ "edit_rel", "trash_rel" }) do
        d.tap(center(p:abs(p[k])))
        d.wait(0.5)
        d.check(top() == p, "its " .. k:gsub("_rel", "") .. " button closes nothing yet")
    end
    d.tap(10, 10)
    d.wait(0.5)
    d.check(top() == p, "a tap beside it does nothing")
    -- Add comment: the comment dialog; CANCEL leaves the note as it was
    d.tap(center(p:abs(p.add_rel)))
    d.wait(1)
    local c
    for _, w in ipairs(UIManager._window_stack) do
        if w.widget.name == "pbui_comment_dialog" then c = w.widget end
    end
    d.check(c ~= nil, "add comment opens the comment dialog")
    d.tap(center(c:abs(c.left_rel)))
    d.wait(1)
    d.check(top() == p and small.drawer == nil and small.note == nil, "CANCEL: back to the preview, the note as it was")
    d.tap(center(p:abs(p.close_rel)))
    d.wait(1)
    d.check(top() == m, "× closes it, back to note mode")

    -- Reading, the tall one: scaled down, framed within the dialog
    NoteMode.exit(ui)
    d.wait(1)
    d.tap(center(iconFor(tall).frame))
    d.wait(1)
    p = top()
    local t = tall.pbui_snapshot
    local r = p:abs(p.image_rel)
    d.check(p.name == "pbui_snap_preview" and p.image:getHeight() < t.rect.h, "the tall crop scaled down: "
        .. p.image:getWidth() .. "x" .. p.image:getHeight())
    local ratio_in, ratio_out = t.rect.w / t.rect.h, p.image:getWidth() / p.image:getHeight()
    d.check(math.abs(ratio_in - ratio_out) < 0.02, "its shape kept")
    d.check(r.y + r.h < p.dialog.y + p.dialog.h and p.dialog.y >= 0 and p.dialog.y + p.dialog.h <= Screen_h(),
        "within the dialog, on the screen")
    d.shot("snappreview-tall")
    p:onClose()
    d.wait(0.5)

    -- The cache lost: the crop made again for it
    os.remove(SnapNote.CACHE_DIR .. "/" .. s.crop)
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    d.tap(center(iconFor(small).frame))
    d.wait(1)
    p = top()
    d.check(p.image ~= nil, "the crop made again for the preview")
    p:onClose()
    d.wait(0.5)

    -- Tidied away
    for it in pairs(made) do
        os.remove(it.pbui_snapshot.file)
        os.remove(SnapNote.CACHE_DIR .. "/" .. it.pbui_snapshot.crop)
        table.remove(ui.annotation.annotations, Annotations.indexOf(ui.highlight, it))
    end
    d.wait(0.5)
end
