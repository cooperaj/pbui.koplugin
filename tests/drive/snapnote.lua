-- Screenshot notes saved (snapnote.lua): ✓ on note mode's area adds a page bookmark at the
-- area's middle word with pbui_snapshot; the full page and the crop written, by day in
-- night mode too; the crop made again if the cache loses it; the page's own bookmark
-- toggles past it, and deleting that leaves the screenshot.
return function(d)
    local Event = require("ui/event")
    local RenderImage = require("ui/renderimage")
    local UIManager = require("ui/uimanager")
    local lfs = require("libs/libkoreader-lfs")
    local Annotations = require("pbui/notes/annotations")
    local NoteMode = require("pbui/notes/notemode")
    local SnapNote = require("pbui/snap/snapnote")
    local SnapFiles = require("pbui/snap/snapfiles")

    local ui = d.reader()
    ui:handleEvent(Event:new("GotoPage", 12))
    d.wait(1)
    G_reader_settings:saveSetting("pbui_note_help", false)
    local m = NoteMode.enter(ui, {})
    d.wait(1)
    local function center(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    local function exists(path)
        return lfs.attributes(path, "mode") == "file"
    end
    local annotations = function()
        return ui.annotation.annotations
    end
    local made = {}

    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local b = m:snapBounds()

    -- An area over the text, ✓
    local function take(x0, y0, x1, y1)
        local before = #annotations()
        d.pan(x0, y0, x1, y1)
        local a = m.snapshot
        local area = a:rect()
        d.tap(center(a:buttonRect("apply")))
        d.wait(1)
        local item
        for _index, it in ipairs(annotations()) do
            if it.pbui_snapshot and not made[it] then item = it end
        end
        d.check(#annotations() == before + 1 and item ~= nil, "✓ saved a note")
        made[item] = true
        return item, area
    end

    local item, area = take(b.x + 150, b.y + 300, b.x + 750, b.y + 700)
    local s = item.pbui_snapshot
    d.check(m.snapshot == nil and m.tool == "camera", "the area gone, the camera still chosen")
    d.check(
        item.drawer == nil and type(item.page) == "string",
        "a page bookmark at an xpointer: " .. tostring(item.page)
    )
    d.check(
        s.word and s.word.text and item.page == s.word.pos0,
        "tied to a word: " .. tostring(s.word and s.word.text)
    )
    d.check(
        item.datetime and item.pageno == 12,
        "KOReader's datetime and page number: " .. tostring(item.pageno)
    )
    local p0 = m:toPage(area)
    d.check(
        s.rect.x == p0.x and s.rect.y == p0.y,
        ("its area on the page: %d,%d %dx%d"):format(s.rect.x, s.rect.y, s.rect.w, s.rect.h)
    )
    d.check(
        s.file:match("/pbui%-note_[^/]+_p12_%d%d%d%d%-%d%d%-%d%d_%d%d%d%d%d%d%.png$") ~= nil,
        "named for the book and page: " .. s.file
    )
    d.check(exists(s.file), "the full image written")
    local image = RenderImage:renderImageFile(s.file)
    d.check(
        image and image:getWidth() == s.w and image:getHeight() == s.h and s.h == m.page.area_h,
        ("the page at full size: %dx%d"):format(image:getWidth(), image:getHeight())
    )
    local corner = image:getPixel(2, 2):getColor8().a
    d.check(corner > 200, "by day: " .. corner)
    image:free()
    local crop_path = SnapFiles.CACHE_DIR .. "/" .. s.crop
    local crop = RenderImage:renderImageFile(crop_path)
    d.check(
        crop and crop:getWidth() == s.rect.w and crop:getHeight() == s.rect.h,
        "the crop written, the area's size"
    )
    crop:free()

    -- The crop made again once the cache loses it
    os.remove(crop_path)
    d.check(
        SnapNote.cropPath(item) == crop_path and exists(crop_path),
        "the crop made again from the full image"
    )

    -- The page isn't bookmarked by it; its own bookmark toggles on and off past it
    d.check(not ui.bookmark:isPageBookmarked(), "the page not bookmarked by the screenshot")
    ui.bookmark:toggleBookmark()
    d.wait(0.5)
    d.check(ui.bookmark:isPageBookmarked(), "the page's own bookmark added")
    ui.bookmark:toggleBookmark()
    d.wait(0.5)
    d.check(
        not ui.bookmark:isPageBookmarked() and Annotations.indexOf(ui.highlight, item) ~= nil,
        "its bookmark gone, the screenshot kept"
    )

    -- Colour kept: a word marked yellow, then a screenshot over it. LodePNG writes a page
    -- with no colour in it as grey (the first shot here), and one with colour as colour
    local function colourType(path)
        local f = io.open(path, "rb")
        local head = f:read(26)
        f:close()
        return head:byte(26) -- IHDR's colour type: 0 grey, 2 RGB, 6 RGBA
    end
    d.check(colourType(s.file) == 0, "a page without colour written grey")
    d.tap(center(m:button("marker").rect))
    d.wait(0.5)
    ui.view.highlight.saved_color = "yellow"
    local marks = #annotations()
    d.tap(b.x + 300, b.y + 150)
    d.wait(1)
    local mark = annotations()[#annotations()]
    for _index, a in ipairs(annotations()) do
        if a.color == "yellow" and not a.pbui_snapshot then mark = a end
    end
    d.check(#annotations() == marks + 1, "a word marked yellow")
    d.tap(center(m:button("camera").rect))
    d.wait(0.5)
    local item3 = take(b.x + 100, b.y + 100, b.x + 900, b.y + 250)
    local ctype = colourType(item3.pbui_snapshot.file)
    d.check(ctype == 2 or ctype == 6, "a page with colour written in colour: " .. ctype)
    local crop3 =
        RenderImage:renderImageFile(SnapFiles.CACHE_DIR .. "/" .. item3.pbui_snapshot.crop)
    local yellow = false
    for y = 0, crop3:getHeight() - 1, 2 do
        for x = 0, crop3:getWidth() - 1, 2 do
            local c = crop3:getPixel(x, y):getColorRGB32()
            if c.r > 200 and c.g > 200 and c.b < 150 then
                yellow = true
                break
            end
        end
        if yellow then break end
    end
    crop3:free()
    d.check(yellow, "the yellow in the crop")
    made[mark] = "mark"

    -- In night mode: the page by day all the same
    local was = G_reader_settings:isTrue("night_mode")
    if not was then UIManager:broadcastEvent(Event:new("ToggleNightMode")) end
    d.wait(1)
    local item2 = take(b.x + 150, b.y + 800, b.x + 750, b.y + 1100)
    image = RenderImage:renderImageFile(item2.pbui_snapshot.file)
    corner = image:getPixel(2, 2):getColor8().a
    d.check(corner > 200, "taken in night mode, by day: " .. corner)
    image:free()
    -- The yellow word, taken in night mode: yellow, its text black, as by day
    local item4 = take(b.x + 100, b.y + 100, b.x + 900, b.y + 250)
    local crop4 =
        RenderImage:renderImageFile(SnapFiles.CACHE_DIR .. "/" .. item4.pbui_snapshot.crop)
    local seen = {}
    for y = 0, crop4:getHeight() - 1, 3 do
        for x = 0, crop4:getWidth() - 1, 3 do
            local c = crop4:getPixel(x, y):getColorRGB32()
            if not (c.r == c.g and c.g == c.b) then
                local k = ("%d,%d,%d"):format(c.r, c.g, c.b)
                seen[k] = (seen[k] or 0) + 1
            end
        end
    end
    crop4:free()
    local top, n = "none", 0
    for k, v in pairs(seen) do
        if v > n then
            top, n = k, v
        end
    end
    local r, g, bl = top:match("(%d+),(%d+),(%d+)")
    d.check(
        r and tonumber(r) > 200 and tonumber(g) > 200 and tonumber(bl) < 150,
        "the yellow word in night mode, yellow: " .. top
    )
    d.copy(SnapFiles.CACHE_DIR .. "/" .. item4.pbui_snapshot.crop, "snapnote-crop-night-colour")
    if not was then UIManager:broadcastEvent(Event:new("ToggleNightMode")) end
    d.wait(0.5)
    d.shot("snapnote-saved")

    -- Copies to look at, beside the screenshots
    for tag, it in pairs { day = item, night = item2, colour = item3 } do
        d.copy(it.pbui_snapshot.file, "snapnote-full-" .. tag)
        d.copy(SnapFiles.CACHE_DIR .. "/" .. it.pbui_snapshot.crop, "snapnote-crop-" .. tag)
    end

    -- Tidied away
    NoteMode.exit(ui)
    for it in pairs(made) do
        if it.pbui_snapshot then os.remove(it.pbui_snapshot.file) end
        if it.pbui_snapshot then os.remove(SnapFiles.CACHE_DIR .. "/" .. it.pbui_snapshot.crop) end
        for i, a in ipairs(annotations()) do
            if a == it then
                table.remove(annotations(), i)
                break
            end
        end
    end
    d.wait(0.5)
end
