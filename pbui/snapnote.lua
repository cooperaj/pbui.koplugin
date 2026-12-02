--[[--
Screenshot notes (note mode's camera, snapshot.lua): what ✓ saves, kept on KOReader's own
note so it goes wherever the book's notes go.

- The full image: the page as KOReader draws it by day at full size (note mode draws it
  again for this: not the smaller picture, the toolbar or the area's lines), written with
  KOReader's writePNG into its screenshot folder (Screenshoter:getScreenshotDir) as
  `pbui-note_<book>_p<page>_<YYYY-MM-DD_HHMMSS>.png`: a file a reader sees is a note of
  this book's, from that page. In colour when there's colour on it (LodePNG writes a page
  without any as grey).
- The crop: the area cut from the same buffer, in KOReader's cache folder
  (cache/pbui-snapshots/, same name); made again from the full image if the cache is
  cleared (cropPath).
- The note: the firmware ties a screenshot to the word in the middle of its area, marking
  nothing on the page without a comment. Here, a KOReader page bookmark at that word (its
  xpointer in a flowing book, so it follows reflow; the page number in a paged one), added
  as ReaderBookmark adds one (chapter, datetime, pageno by KOReader's addItem), with
  `pbui_snapshot = { file, rect = {x, y, w, h} in the image's pixels, w, h = the image's
  size, crop = the crop's file name, word = {pos0, pos1, text} if there was one }`.

KOReader takes any note that isn't a highlight for its page's bookmark (ReaderBookmark's
getDogearBookmarkIndex): the flag would show and its toggle would delete the screenshot.
install() has it look past screenshot notes, so the page's own bookmark is the only one.
Without the plugin, KOReader shows the note as a page bookmark.
]]

local DataStorage = require("datastorage")
local Device = require("device")
local Event = require("ui/event")
local RenderImage = require("ui/renderimage")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T = require("ffi/util").template
local util = require("util")
local _ = require("gettext")

local Annotations = require("pbui/annotations")

local SnapNote = {}

SnapNote.CACHE_DIR = DataStorage:getDataDir() .. "/cache/pbui-snapshots"

--- A screenshot note's own field, or nil
function SnapNote.of(item)
    return item and item.pbui_snapshot
end

-- The word at the middle of rect (on the page as KOReader draws it): the middle itself
-- first, then points ever further out within rect, an eighth of it apart
local function middleWord(ui, rect)
    local doc, view = ui.document, ui.view
    local cx, cy = rect.x + rect.w / 2, rect.y + rect.h / 2
    local sx, sy = math.max(1, rect.w / 8), math.max(1, rect.h / 8)
    local points = {}
    for i = -4, 4 do
        for j = -4, 4 do
            table.insert(points, { x = cx + i * sx, y = cy + j * sy, d = i * i + j * j })
        end
    end
    table.sort(points, function(a, b) return a.d < b.d end)
    for _, p in ipairs(points) do
        local pos = view:screenToPageTransform({ x = math.floor(p.x), y = math.floor(p.y) })
        if pos then
            local ok, word = pcall(doc.getWordFromPosition, doc, pos)
            if ok and word and (word.pos0 or word.pos) then return word, pos end
        end
    end
end

--- Where a screenshot of rect (on the page as KOReader draws it) is tied: its bookmark's
--- page (an xpointer or a page number), its page number, and its word if there's one.
function SnapNote.anchor(ui, rect)
    local doc = ui.document
    local word, pos = middleWord(ui, rect)
    if ui.rolling then
        local xp = word and word.pos0 or doc:getXPointer()
        local w = word and { pos0 = word.pos0, pos1 = word.pos1, text = word.word }
        return xp, doc:getPageFromXPointer(xp), w
    end
    local page = (pos and pos.page) or ui.view.state.page
    local w = word and { pos0 = word.pos0 or word.pos, pos1 = word.pos1 or word.pos, text = word.word }
    return page, page, w
end

-- A file name's part from the book's, safe on any file system
local function bookName(ui)
    local _, name = util.splitFilePathName(ui.document.file or "book")
    local base = util.splitFileNameSuffix(name)
    return (util.getSafeFilename(base):gsub("%s+", "_"))
end

local function screenshotDir(ui)
    if ui.screenshot then return ui.screenshot:getScreenshotDir() end
    return require("ui/widget/screenshoter").default_dir
end

-- Written as KOReader's screenshots are (fb:shot)
local function writePNG(bb, path)
    bb:writePNG(path, Device:hasBGRFrameBuffer())
end

--- Saves a screenshot note of rect (on the page as KOReader draws it) from page_bb (the
--- page as KOReader draws it by day, at full size, unflagged). Returns the note, or nil if it couldn't be
--- written.
function SnapNote.save(ui, page_bb, rect)
    local iw, ih = page_bb:getWidth(), page_bb:getHeight()
    local x = math.max(0, math.min(iw - 1, rect.x))
    local y = math.max(0, math.min(ih - 1, rect.y))
    local w = math.max(1, math.min(iw - x, rect.w))
    local h = math.max(1, math.min(ih - y, rect.h))
    local page, pageno, word = SnapNote.anchor(ui, { x = x, y = y, w = w, h = h })
    local name = ("pbui-note_%s_p%d_%s.png"):format(bookName(ui), pageno or 0, os.date("%Y-%m-%d_%H%M%S"))
    local dir = screenshotDir(ui)
    local file = dir .. "/" .. name
    if not (util.makePath(dir) and util.makePath(SnapNote.CACHE_DIR)) then
        logger.warn("pbui: no folder for the screenshot", dir)
        return
    end
    local ok, err = pcall(writePNG, page_bb, file)
    if not ok then
        logger.warn("pbui: screenshot not written", file, err)
        return
    end
    local crop = page_bb:viewport(x, y, w, h)
    ok, err = pcall(writePNG, crop, SnapNote.CACHE_DIR .. "/" .. name)
    if not ok then logger.warn("pbui: screenshot crop not written", err) end
    -- As ReaderBookmark:toggleBookmark adds a page bookmark, with the screenshot on it
    local chapter = ui.toc:getTocTitleByPage(page)
    if chapter == "" then chapter = nil end
    local item = {
        page = page,
        text = chapter and T(_("in %1"), chapter) or nil,
        chapter = chapter,
        pbui_snapshot = { file = file, rect = { x = x, y = y, w = w, h = h }, w = iw, h = ih,
                          crop = name, word = word },
    }
    local index = ui.annotation:addItem(item)
    ui:handleEvent(Event:new("AnnotationsModified", { item, index_modified = index }))
    logger.info("pbui: screenshot note saved", file)
    return item
end

--- The crop's file, made again from the full image if it's gone; nil if neither is there.
function SnapNote.cropPath(item)
    local s = SnapNote.of(item)
    if not s then return end
    local path = SnapNote.CACHE_DIR .. "/" .. s.crop
    if lfs.attributes(path, "mode") == "file" then return path end
    if lfs.attributes(s.file, "mode") ~= "file" or not util.makePath(SnapNote.CACHE_DIR) then return end
    local image = RenderImage:renderImageFile(s.file)
    if not image then return end
    local r = s.rect
    local ok = pcall(writePNG, image:viewport(r.x, r.y, r.w, r.h), path)
    image:free()
    return ok and path or nil
end

--- KOReader's page bookmark lookup, looking past screenshot notes (once per reader).
function SnapNote.install(ui)
    local bookmark = ui.bookmark
    if not bookmark or bookmark.pbui_snap_dogear then return end
    bookmark.pbui_snap_dogear = true
    local own = bookmark.getDogearBookmarkIndex
    bookmark.getDogearBookmarkIndex = function(self, pn_or_xp)
        local annotation = self.ui.annotation
        local all = annotation.annotations
        local others
        for i, a in ipairs(all) do
            if a.pbui_snapshot then
                if not others then
                    others = {}
                    for k = 1, i - 1 do others[k] = all[k] end
                end
            elseif others then
                table.insert(others, a)
            end
        end
        if not others then return own(self, pn_or_xp) end
        -- Asked of the list without them, the answer found again in the whole list
        annotation.annotations = others
        local ok, index = pcall(own, self, pn_or_xp)
        annotation.annotations = all
        if not ok then error(index) end
        return index and Annotations.indexOf(self.ui.highlight, others[index]) or nil
    end
end

return SnapNote
