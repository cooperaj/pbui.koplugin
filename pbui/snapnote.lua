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

A comment (addComment): the firmware then highlights the word, so the note becomes a
KOReader highlight on it, with its note and colour, saved as KOReader saves one (datetime
and pbui_snapshot carried over, `own_anchor` set: the highlight is the screenshot's own).
Its comment taken away (removeComment), a highlight of the screenshot's own goes back to
being a page bookmark; one that was there before keeps its highlight.

Deleting (the preview's trash): deleteAll takes the note out (KOReader's highlight delete,
or the bookmark taken out as ReaderBookmark does) and removes the full image and the crop;
deleteScreenshot removes the files and pbui_snapshot from a commented note, leaving a
plain comment highlight (user, 2026-11-30).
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
    local item = SnapNote.addBookmark(ui, page, {
        pbui_snapshot = { file = file, rect = { x = x, y = y, w = w, h = h }, w = iw, h = ih,
                          crop = name, word = word },
    })
    logger.info("pbui: screenshot note saved", file)
    return item
end

--- A page bookmark at page (an xpointer or page number) added as
--- ReaderBookmark:toggleBookmark adds one, with fields (datetime among them, if given).
function SnapNote.addBookmark(ui, page, fields)
    local chapter = ui.toc:getTocTitleByPage(page)
    if chapter == "" then chapter = nil end
    local item = {
        page = page,
        text = chapter and T(_("in %1"), chapter) or nil,
        chapter = chapter,
    }
    for k, v in pairs(fields) do item[k] = v end
    local index = ui.annotation:addItem(item)
    ui:handleEvent(Event:new("AnnotationsModified", { item, index_modified = index }))
    return item
end

-- A page bookmark taken out, as ReaderBookmark:toggleBookmark removes one
local function removeBookmark(ui, item)
    local index = Annotations.indexOf(ui.highlight, item)
    if not index then return end
    table.remove(ui.annotation.annotations, index)
    ui:handleEvent(Event:new("AnnotationsModified", { item, index_modified = -index }))
end

-- The full image and the crop, removed
local function removeFiles(s)
    if s.file then os.remove(s.file) end
    if s.crop then os.remove(SnapNote.CACHE_DIR .. "/" .. s.crop) end
end

--- A screenshot note deleted, with its files.
function SnapNote.deleteAll(ui, item)
    local s = item.pbui_snapshot
    if item.drawer then
        local index = Annotations.indexOf(ui.highlight, item)
        if index then ui.highlight:deleteHighlight(index) end
    else
        removeBookmark(ui, item)
    end
    if s then removeFiles(s) end
end

--- A screenshot note's screenshot deleted: a commented one stays as a plain comment
--- highlight; one without a comment goes altogether. Returns what's left, if anything.
function SnapNote.deleteScreenshot(ui, item)
    local s = item.pbui_snapshot
    if not (item.drawer and item.note and item.note:match("%S")) then
        SnapNote.deleteAll(ui, item)
        return
    end
    item.pbui_snapshot = nil
    if s then removeFiles(s) end
    ui.annotation:onAnnotationsModified({ item })
    return item
end

--- Whether a comment can be added: the note is a bookmark with a word to highlight.
function SnapNote.canComment(item)
    local s = SnapNote.of(item)
    return s ~= nil and (item.drawer ~= nil or (s.word ~= nil and s.word.pos0 ~= nil))
end

--- A comment (and its highlight colour) on a screenshot note. A bookmark becomes a
--- highlight on its word; a highlight gets the note. Returns the note as it now is.
function SnapNote.addComment(ui, item, text, color)
    local hl = ui.highlight
    if item.drawer then
        if color then Annotations.recolor(hl, item, color) end
        Annotations.setNote(hl, item, text)
        return item
    end
    local s = item.pbui_snapshot
    local word = s.word
    if not (word and word.pos0) then return item end
    removeBookmark(ui, item)
    local page = type(word.pos0) == "table" and word.pos0.page or nil
    hl.selected_text = {
        is_extended = true, -- the word alone, not stretched to the sentence
        datetime = item.datetime,
        color = color or hl.view.highlight.saved_color,
        note = text,
        text = word.text,
        pos0 = word.pos0,
        pos1 = word.pos1,
        pboxes = page and ui.document:getPageBoxesFromPositions(page, word.pos0, word.pos1) or nil,
    }
    local index = hl:saveHighlight()
    hl.selected_text = nil
    local new = index and ui.annotation.annotations[index]
    if not new then return item end
    new.pbui_snapshot = s
    s.own_anchor = true
    -- As Annotations.saveSelection: an older KOReader may save it without its note
    if new.note ~= text then Annotations.setNote(hl, new, text) end
    hl:clear()
    return new
end

--- A screenshot note's comment taken away: its own highlight goes back to a page bookmark
--- at its word; a highlight that was there before stays, without the note. Returns the
--- note as it now is.
function SnapNote.removeComment(ui, item)
    local hl = ui.highlight
    local s = item.pbui_snapshot
    if not (item.drawer and s and s.own_anchor) then
        Annotations.setNote(hl, item, nil)
        return item
    end
    local index = Annotations.indexOf(hl, item)
    if index then hl:deleteHighlight(index) end
    s.own_anchor = nil
    local page = ui.rolling and item.pos0 or (s.word and s.word.pos0 and s.word.pos0.page) or item.pageno
    return SnapNote.addBookmark(ui, page, { datetime = item.datetime, pbui_snapshot = s })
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
