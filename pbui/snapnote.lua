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
  size, crop = the crop's file name, word = {pos0, pos1, text, box} if there was one,
  title = its name once renamed }`.

KOReader takes any note that isn't a highlight for its page's bookmark (ReaderBookmark's
getDogearBookmarkIndex): the flag would show and its toggle would delete the screenshot.
install() has it look past screenshot notes, so the page's own bookmark is the only one.
Without the plugin, KOReader shows the note as a page bookmark.

A comment (addComment): the firmware then highlights the word, so the note becomes a
KOReader highlight on it, with its note and colour, saved as KOReader saves one (datetime
and pbui_snapshot carried over, `own_anchor` set: the highlight is the screenshot's own).
Its comment taken away (removeComment), a highlight of the screenshot's own goes back to
being a page bookmark; one that was there before keeps its highlight.

Its highlight moved (Edit borders, the popup's handles), the anchor follows its new ends
(followMove).

Edit screenshot (replace): the area taken again from the page, the old files removed, the
note tied to the new area's middle word (a bookmark moved there, a highlight of its own
moved there with its comment). Each screenshot keeps its word's box on the page as it was
taken (word.box), so an edit can find the area again after the text reflows.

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

--- A screenshot note's name: "Screenshot" until it's renamed (the notes tab's Rename
--- screenshot, the `notes-snapshot-row-menu` capture).
function SnapNote.title(item)
    local s = item and item.pbui_snapshot
    return s and s.title or _("Screenshot")
end

--- Renames a screenshot note.
function SnapNote.rename(ui, item, title)
    local s = item.pbui_snapshot
    if not s then return end
    s.title = title
    ui.annotation:onAnnotationsModified({ item })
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
    local w, page, pageno
    if ui.rolling then
        local xp = word and word.pos0 or doc:getXPointer()
        w = word and { pos0 = word.pos0, pos1 = word.pos1, text = word.word }
        page, pageno = xp, doc:getPageFromXPointer(xp)
    else
        page = (pos and pos.page) or ui.view.state.page
        pageno = page
        w = word and { pos0 = word.pos0 or word.pos, pos1 = word.pos1 or word.pos, text = word.word }
    end
    -- The word as KOReader shows a selection's text (its lookup keeps the space after it);
    -- where it is on the page now: an edit moves the area by as much as it moves
    if w then
        w.text = w.text and util.cleanupSelectedText(w.text)
        local box = SnapNote.wordBox(ui, w)
        w.box = box and { x = box.x, y = box.y, w = box.w, h = box.h }
    end
    return page, pageno, w
end

--- A screenshot note's word's box on the page as KOReader draws it now, or nil if it
--- isn't on the page shown.
function SnapNote.wordBox(ui, word)
    if not (word and word.pos0) then return end
    local doc, hl = ui.document, ui.highlight
    local boxes
    if ui.rolling then
        if not doc:isXPointerInCurrentPage(word.pos0) then return end
        boxes = Annotations.screenBoxes(hl, doc:getScreenBoxesFromPositions(word.pos0, word.pos1, true))
    elseif type(word.pos0) == "table" and word.pos0.page == ui.view.state.page then
        boxes = Annotations.screenBoxes(hl, doc:getPageBoxesFromPositions(word.pos0.page, word.pos0, word.pos1),
            word.pos0.page)
    end
    return boxes and boxes[1]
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
-- The full image and the crop of rect written from page_bb; the screenshot's fields (but
-- own_anchor) and where it's tied, or nil if they couldn't be written. avoid: a file name
-- not to take (an edit's old one, if made in the same second)
local function writeShot(ui, page_bb, rect, avoid)
    local iw, ih = page_bb:getWidth(), page_bb:getHeight()
    local x = math.max(0, math.min(iw - 1, rect.x))
    local y = math.max(0, math.min(ih - 1, rect.y))
    local w = math.max(1, math.min(iw - x, rect.w))
    local h = math.max(1, math.min(ih - y, rect.h))
    local page, pageno, word = SnapNote.anchor(ui, { x = x, y = y, w = w, h = h })
    local stem = ("pbui-note_%s_p%d_%s"):format(bookName(ui), pageno or 0, os.date("%Y-%m-%d_%H%M%S"))
    local name = stem .. ".png"
    if name == avoid then name = stem .. "_2.png" end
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
    return { file = file, rect = { x = x, y = y, w = w, h = h }, w = iw, h = ih, crop = name, word = word }, page
end

function SnapNote.save(ui, page_bb, rect)
    local shot, page = writeShot(ui, page_bb, rect)
    if not shot then return end
    local item = SnapNote.addBookmark(ui, page, { pbui_snapshot = shot })
    logger.info("pbui: screenshot note saved", shot.file)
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

--- A screenshot note's screenshot taken again (its preview's Edit screenshot): rect from
--- page_bb, as save takes one. The old files go; the note is tied to the new area's
--- middle word: a bookmark moves to it, a highlight of the screenshot's own moves to it
--- with its comment and colour (one there before stays where it is). Returns the note as
--- it now is (or as it was, if the files couldn't be written).
function SnapNote.replace(ui, item, page_bb, rect)
    local old = item.pbui_snapshot
    local shot, page = writeShot(ui, page_bb, rect, old and old.crop)
    if not shot then return item end
    if old then removeFiles(old) end
    shot.own_anchor = old and old.own_anchor
    local hl = ui.highlight
    local new = item
    if not item.drawer then
        removeBookmark(ui, item)
        new = SnapNote.addBookmark(ui, page, { datetime = item.datetime, pbui_snapshot = shot })
    elseif shot.own_anchor and shot.word and shot.word.pos0 then
        local w = shot.word
        local wpage = type(w.pos0) == "table" and w.pos0.page or nil
        -- The new screenshot on it first: moving it, followMove sees that one (already
        -- tied to these ends) and leaves the old alone
        item.pbui_snapshot = shot
        new = Annotations.moveHighlight(hl, item, {
            text = w.text, pos0 = w.pos0, pos1 = w.pos1,
            pboxes = wpage and ui.document:getPageBoxesFromPositions(wpage, w.pos0, w.pos1) or nil,
        })
        new.pbui_snapshot = shot
        ui.annotation:onAnnotationsModified({ new })
    else
        item.pbui_snapshot = shot
        ui.annotation:onAnnotationsModified({ item })
    end
    logger.info("pbui: screenshot note taken again", shot.file)
    return new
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

-- A screenshot's highlight moved (its menu's Edit borders, the popup's handles: the firmware
-- lets the anchor word be chosen that way, the `snapshot-edit-borders` capture): its
-- anchor is the highlight's new ends. Its area is first brought to the page as it's laid
-- out now (by as much as the old word has moved since it was taken), then the new word's
-- box kept with it, so Edit screenshot still finds the area.
local function followMove(hl, _old, new)
    local s = new.pbui_snapshot
    if not s then return end
    local ui = hl.ui
    local word = s.word
    local was = word and word.box
    local now = was and SnapNote.wordBox(ui, word)
    if now and s.rect then
        s.rect.x = s.rect.x + now.x - was.x
        s.rect.y = s.rect.y + now.y - was.y
    end
    local w = { pos0 = new.pos0, pos1 = new.pos1, text = new.text and util.cleanupSelectedText(new.text) }
    local box = SnapNote.wordBox(ui, w)
    w.box = box and { x = box.x, y = box.y, w = box.w, h = box.h }
    s.word = w
end
table.insert(Annotations.MOVED_HOOKS, followMove)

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
