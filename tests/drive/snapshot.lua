-- Note mode's camera (snapshot.lua): the toolbar's camera between the eraser and the notes
-- list; a tap makes an area of the default size there, a drag one of its own; the minimum;
-- corners resize it, a drag inside moves it, both kept on the page; × ✓ hidden while
-- dragging and placed beside a small area; × drops it, ✓ hands on its box on the page; a
-- change of tool drops it; while it's up a swipe off it doesn't turn the page.
return function(d)
    local Event = require("ui/event")
    local NoteMode = require("pbui/notes/notemode")

    d.reader():handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(d.reader(), {})
    d.wait(1)
    local function center(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    local function snap()
        return m.snapshot
    end

    -- The camera, between the eraser and the notes list
    local eraser, camera, list = m:button("eraser").rect, m:button("camera"), m:button("list").rect
    d.check(
        camera and camera.rect.x > eraser.x and camera.rect.x < list.x,
        "the camera between the eraser and the list"
    )
    d.tap(center(camera.rect))
    d.wait(0.5)
    d.check(m.tool == "camera", "the camera chosen")
    d.shot("snapshot-tool")

    local b = m:snapBounds()
    -- A tap: the default area, a third of the page across by a tenth down, centred there
    local tx, ty = b.x + math.floor(b.w / 2), b.y + math.floor(b.h / 2)
    d.tap(tx, ty)
    d.wait(0.5)
    local a = snap()
    d.check(a ~= nil and not a.dragging, "a tap: an area")
    local r = a:rect()
    d.check(
        math.abs(r.w - b.w / 3) <= 1 and math.abs(r.h - b.h / 10) <= 1,
        ("the default size: %dx%d"):format(r.w, r.h)
    )
    d.check(
        math.abs(r.x + r.w / 2 - tx) <= 1 and math.abs(r.y + r.h / 2 - ty) <= 1,
        "centred on the tap"
    )
    d.check(
        a.box and a.box_state == "down" and a.box.y >= r.y + r.h,
        "× ✓ below the low area: " .. tostring(a.box_state)
    )
    d.check(m.frozen, "the page still under it")
    d.shot("snapshot-tap")

    -- × drops it; the camera stays
    d.tap(center(a:buttonRect("cancel")))
    d.wait(0.5)
    d.check(snap() == nil and m.tool == "camera", "× dropped it, the camera still chosen")
    d.check(not m.frozen, "the page drawn again")

    -- A drag: the area from where it started to where it was let go; mid-drag, no × ✓
    local x0, y0, x1, y1 = b.x + 200, b.y + 300, b.x + 800, b.y + 800
    d.drag(x0, y0, x1, y1)
    a = snap()
    d.check(a and a.dragging and a.drag.kind == "new", "dragging out an area")
    d.shot("snapshot-dragging")
    d.release(x1, y1)
    r = a:rect()
    d.check(
        r.x == x0 and r.y == y0 and r.w == x1 - x0 and r.h == y1 - y0,
        ("the dragged area: %d,%d %dx%d"):format(r.x, r.y, r.w, r.h)
    )
    d.check(a.box_state == "inside" and not a.dragging, "× ✓ inside a big area")
    d.shot("snapshot-area")

    -- The bottom-right corner, dragged: bigger
    d.pan(r.x + r.w - 5, r.y + r.h - 5, r.x + r.w + 95, r.y + r.h + 145)
    local r2 = a:rect()
    d.check(
        r2.x == r.x and r2.y == r.y and r2.w == r.w + 100 and r2.h == r.h + 150,
        ("the corner resized it: %dx%d"):format(r2.w, r2.h)
    )
    -- Moved from inside (off the corners and × ✓), past the page's edge: kept on the page
    local mx, my = r2.x + 100, r2.y + math.floor(r2.h / 2)
    d.pan(mx, my, 5, 5)
    local r3 = a:rect()
    d.check(
        r3.x == b.x and r3.y == b.y and r3.w == r2.w and r3.h == r2.h,
        ("moved, kept on the page: %d,%d"):format(r3.x, r3.y)
    )
    -- The top-left past the bottom-right: kept the minimum
    d.pan(r3.x + 5, r3.y + 5, r3.x + r3.w + 300, r3.y + r3.h + 300)
    local r4 = a:rect()
    d.check(
        r4.w == a.min and r4.h == a.min and r4.x + r4.w == r3.x + r3.w,
        ("the minimum: %dx%d"):format(r4.w, r4.h)
    )
    d.check(a.box_state ~= "inside", "× ✓ beside the small area: " .. a.box_state)
    d.shot("snapshot-small")

    -- A swipe off it doesn't turn the page
    local page = d.reader().document:getCurrentPage()
    d.swipe(b.x + b.w - 100, b.y + b.h - 300, b.x + 100, b.y + b.h - 300)
    d.check(
        d.reader().document:getCurrentPage() == page and snap() == a,
        "a swipe off it: same page, still up"
    )

    -- ✓: its box on the page as KOReader draws it, the area dropped, the camera chosen
    local got
    local own_apply = m.applySnapshot
    m.applySnapshot = function(_self, area)
        got = area
    end
    r = a:rect()
    d.tap(center(a:buttonRect("apply")))
    d.wait(0.5)
    local p0 = m:toPage(r)
    d.check(
        got and got.x == p0.x and got.y == p0.y and got.w > r.w,
        "✓ handed on its box on the page: "
            .. (got and ("%d,%d %dx%d"):format(got.x, got.y, got.w, got.h) or "nothing")
    )
    d.check(snap() == nil and m.tool == "camera", "✓ dropped it, the camera still chosen")
    m.applySnapshot = own_apply

    -- A drag that ends while the finger still moves (pans, then a swipe, not a release):
    -- let go all the same, its × ✓ shown (on the device a quick lift left it dragged)
    m:dropSnapshot()
    d.wait(0.5)
    d.swipe(b.x + 200, b.y + 300, b.x + 700, b.y + 600, 3)
    d.wait(1)
    d.check(
        snap() ~= nil and not snap().drag and snap():buttonRect("apply") ~= nil,
        "a drag ending in a swipe: let go, × ✓ shown"
    )
    d.tap(center(snap():buttonRect("cancel")))
    d.wait(0.5)
    d.check(snap() == nil, "and its × answers")

    -- A drag smaller than the minimum: grown to it, centred on it
    d.pan(b.x + 400, b.y + 400, b.x + 420, b.y + 410)
    r = snap():rect()
    d.check(
        r.w == snap().min and r.h == snap().min and math.abs(r.x + r.w / 2 - (b.x + 410)) <= 1,
        "a short drag grown to the minimum"
    )
    -- A long press and drag makes one too, after another tool drops it
    d.tap(center(m:button("marker").rect))
    d.wait(0.5)
    d.check(snap() == nil and m.tool == "marker", "the marker chosen: the area dropped")
    d.tap(center(camera.rect))
    d.wait(0.5)
    d.hold_drag(b.x + 100, b.y + 100, b.x + 500, b.y + 600)
    r = snap() and snap():rect()
    d.check(r and r.x == b.x + 100 and r.w == 400 and r.h == 500, "a long press and drag: an area")

    -- Leaving the mode drops it
    NoteMode.exit(d.reader())
    d.wait(0.5)
    d.check(NoteMode.state(d.reader()) == nil and m.snapshot == nil, "left the mode")
end
