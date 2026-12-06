--[[--
Screenshot notes (note mode's camera, snapshot.lua): what ✓ saves, kept on KOReader's own
note so it goes wherever the book's notes go.

- The files (snapfiles.lua): the full image, the page by day at full size, in KOReader's
  screenshot folder, and the crop of the area, cached.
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

local Event = require("ui/event")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")
local util = require("util")

local Annotations = require("pbui/notes/annotations")
local Patch = require("pbui/base/patch")
local SnapFiles = require("pbui/snap/snapfiles")

local SnapNote = {}

--- A screenshot note's own field, or nil
function SnapNote.of(item)
    return item and item.pbui_snapshot
end

--- A screenshot note's name: "Screenshot" until it's renamed (the notes tab's Rename
--- screenshot, the `notes-snapshot-row-menu` capture).
function SnapNote.title(item)
    local snapshot = item and item.pbui_snapshot
    return snapshot and snapshot.title or _("Screenshot")
end

--- Renames a screenshot note.
function SnapNote.rename(ui, item, title)
    local snapshot = item.pbui_snapshot
    if not snapshot then return end
    snapshot.title = title
    ui.annotation:onAnnotationsModified { item }
end

-- The word at the middle of rect (on the page as KOReader draws it): the middle itself
-- first, then points ever further out within rect, an eighth of it apart
local function middleWord(ui, rect)
    local doc, view = ui.document, ui.view
    local center_x, center_y = rect.x + rect.w / 2, rect.y + rect.h / 2
    local step_x, step_y = math.max(1, rect.w / 8), math.max(1, rect.h / 8)
    local points = {}
    for i = -4, 4 do
        for j = -4, 4 do
            table.insert(
                points,
                { x = center_x + i * step_x, y = center_y + j * step_y, d = i * i + j * j }
            )
        end
    end
    table.sort(points, function(a, b)
        return a.d < b.d
    end)
    for _index, point in ipairs(points) do
        local pos = view:screenToPageTransform { x = math.floor(point.x), y = math.floor(point.y) }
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
        local xpointer = word and word.pos0 or doc:getXPointer()
        w = word and { pos0 = word.pos0, pos1 = word.pos1, text = word.word }
        page, pageno = xpointer, doc:getPageFromXPointer(xpointer)
    else
        page = (pos and pos.page) or ui.view.state.page
        pageno = page
        w = word
            and { pos0 = word.pos0 or word.pos, pos1 = word.pos1 or word.pos, text = word.word }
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
    local doc, highlight = ui.document, ui.highlight
    local boxes
    if ui.rolling then
        if not doc:isXPointerInCurrentPage(word.pos0) then return end
        boxes = Annotations.screenBoxes(
            highlight,
            doc:getScreenBoxesFromPositions(word.pos0, word.pos1, true)
        )
    elseif type(word.pos0) == "table" and word.pos0.page == ui.view.state.page then
        boxes = Annotations.screenBoxes(
            highlight,
            doc:getPageBoxesFromPositions(word.pos0.page, word.pos0, word.pos1),
            word.pos0.page
        )
    end
    return boxes and boxes[1]
end

-- The files written from page_bb (snapfiles.lua) and where the screenshot's tied: its
-- fields (but own_anchor) and its bookmark's page, or nil if they couldn't be written.
-- avoid: a file name not to take
local function writeShot(ui, page_bb, rect, avoid)
    rect = SnapFiles.clamp(page_bb, rect)
    local page, pageno, word = SnapNote.anchor(ui, rect)
    local shot = SnapFiles.write(ui, page_bb, rect, pageno, avoid)
    if not shot then return end
    shot.word = word
    return shot, page
end

local addBookmark

--- Saves a screenshot note of rect (on the page as KOReader draws it) from page_bb (the
--- page as KOReader draws it by day, at full size, unflagged). Returns the note, or nil
--- if it couldn't be written. Not redrawn: note mode refreshes where the area was.
function SnapNote.save(ui, page_bb, rect)
    local shot, page = writeShot(ui, page_bb, rect)
    if not shot then return end
    local item = addBookmark(ui, page, { pbui_snapshot = shot })
    logger.info("pbui: screenshot note saved", shot.file)
    return item
end

--- A page bookmark at page (an xpointer or page number) added as
--- ReaderBookmark:toggleBookmark adds one, with fields (datetime among them, if given).
function addBookmark(ui, page, fields)
    local chapter = ui.toc:getTocTitleByPage(page)
    if chapter == "" then chapter = nil end
    local item = {
        page = page,
        text = chapter and T(_("in %1"), chapter) or nil,
        chapter = chapter,
    }
    for k, v in pairs(fields) do
        item[k] = v
    end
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

--- A screenshot note deleted, with its files.
function SnapNote.deleteAll(ui, item)
    local snapshot = item.pbui_snapshot
    if item.drawer then
        local index = Annotations.indexOf(ui.highlight, item)
        if index then ui.highlight:deleteHighlight(index) end
    else
        removeBookmark(ui, item)
    end
    if snapshot then SnapFiles.remove(snapshot) end
    Annotations.redrawPage(ui.highlight)
end

--- A screenshot note's screenshot deleted: a commented one stays as a plain comment
--- highlight; one without a comment goes altogether. Returns what's left, if anything.
function SnapNote.deleteScreenshot(ui, item)
    local snapshot = item.pbui_snapshot
    if not (item.drawer and Annotations.hasComment(item)) then
        SnapNote.deleteAll(ui, item)
        return
    end
    item.pbui_snapshot = nil
    if snapshot then SnapFiles.remove(snapshot) end
    ui.annotation:onAnnotationsModified { item }
    Annotations.redrawPage(ui.highlight)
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
    if old then SnapFiles.remove(old) end
    shot.own_anchor = old and old.own_anchor
    local highlight = ui.highlight
    local new = item
    if not item.drawer then
        removeBookmark(ui, item)
        new = addBookmark(ui, page, { datetime = item.datetime, pbui_snapshot = shot })
    elseif shot.own_anchor and shot.word and shot.word.pos0 then
        local w = shot.word
        local wpage = type(w.pos0) == "table" and w.pos0.page or nil
        -- The new screenshot on it first: moving it, followMove sees that one (already
        -- tied to these ends) and leaves the old alone
        item.pbui_snapshot = shot
        new = Annotations.moveHighlight(highlight, item, {
            text = w.text,
            pos0 = w.pos0,
            pos1 = w.pos1,
            pboxes = wpage and ui.document:getPageBoxesFromPositions(wpage, w.pos0, w.pos1) or nil,
        })
        new.pbui_snapshot = shot
        ui.annotation:onAnnotationsModified { new }
    else
        item.pbui_snapshot = shot
        ui.annotation:onAnnotationsModified { item }
    end
    logger.info("pbui: screenshot note taken again", shot.file)
    return new
end

--- Whether a comment can be added: the note is a bookmark with a word to highlight.
function SnapNote.canComment(item)
    local snapshot = SnapNote.of(item)
    return snapshot ~= nil
        and (item.drawer ~= nil or (snapshot.word ~= nil and snapshot.word.pos0 ~= nil))
end

--- A comment (and its highlight colour) on a screenshot note. A bookmark becomes a
--- highlight on its word; a highlight gets the note. Returns the note as it now is.
function SnapNote.addComment(ui, item, text, color)
    local highlight = ui.highlight
    if item.drawer then
        if color then Annotations.recolor(highlight, item, color) end
        Annotations.setComment(highlight, item, text)
        return item
    end
    local snapshot = item.pbui_snapshot
    local word = snapshot.word
    if not (word and word.pos0) then return item end
    removeBookmark(ui, item)
    local page = type(word.pos0) == "table" and word.pos0.page or nil
    highlight.selected_text = {
        is_extended = true, -- the word alone, not stretched to the sentence
        datetime = item.datetime,
        color = color or highlight.view.highlight.saved_color,
        note = text,
        text = word.text,
        pos0 = word.pos0,
        pos1 = word.pos1,
        pboxes = page and ui.document:getPageBoxesFromPositions(page, word.pos0, word.pos1) or nil,
    }
    local index = highlight:saveHighlight()
    highlight.selected_text = nil
    local new = index and ui.annotation.annotations[index]
    if not new then return item end
    new.pbui_snapshot = snapshot
    snapshot.own_anchor = true
    -- As Annotations.saveSelection: an older KOReader may save it without its note
    if new.note ~= text then Annotations.setComment(highlight, new, text) end
    highlight:clear()
    Annotations.redrawPage(highlight)
    return new
end

--- A commented screenshot's mark cleaned (note mode's Clean on its word): the comment and
--- the highlight on its word go, whether the screenshot's own or there before, and the
--- screenshot stays, a page bookmark at its word as one without a comment is (user,
--- 2026-12-03; the firmware's Clean does nothing there, taken for a bug). Returns it.
function SnapNote.clean(ui, item)
    local snapshot = item.pbui_snapshot
    if not (item.drawer and snapshot) then return item end
    snapshot.own_anchor = true
    return SnapNote.removeComment(ui, item)
end

--- A screenshot note's comment taken away: its own highlight goes back to a page bookmark
--- at its word; a highlight that was there before stays, without the note. Returns the
--- note as it now is.
function SnapNote.removeComment(ui, item)
    local highlight = ui.highlight
    local snapshot = item.pbui_snapshot
    if not (item.drawer and snapshot and snapshot.own_anchor) then
        Annotations.setComment(highlight, item, nil)
        return item
    end
    local index = Annotations.indexOf(highlight, item)
    if index then highlight:deleteHighlight(index) end
    snapshot.own_anchor = nil
    local page = ui.rolling and item.pos0
        or (snapshot.word and snapshot.word.pos0 and snapshot.word.pos0.page)
        or item.pageno
    local new = addBookmark(ui, page, { datetime = item.datetime, pbui_snapshot = snapshot })
    Annotations.redrawPage(highlight)
    return new
end

--- A screenshot note's comment, as the comment dialog saves it (notedialogs.lua, through
--- the note's kind; as annotations.lua's COMMENT): addComment and removeComment, and its
--- word as the text it's on while it's a bookmark.
SnapNote.COMMENT = {
    save = function(highlight, item, text, color)
        return SnapNote.addComment(highlight.ui, item, text, color)
    end,
    remove = function(highlight, item)
        return SnapNote.removeComment(highlight.ui, item)
    end,
    quote = function(item)
        return item.drawer and item.text or (item.pbui_snapshot.word or {}).text
    end,
}

--- The crop's file (snapfiles.lua), made again if it's gone; nil if it can't be had.
function SnapNote.cropPath(item)
    return SnapFiles.cropPath(SnapNote.of(item))
end

-- A screenshot's highlight moved (its menu's Edit borders, the popup's handles: the firmware
-- lets the anchor word be chosen that way, the `snapshot-edit-borders` capture): its
-- anchor is the highlight's new ends. Its area is first brought to the page as it's laid
-- out now (by as much as the old word has moved since it was taken), then the new word's
-- box kept with it, so Edit screenshot still finds the area.
local function followMove(highlight, _old, new)
    local snapshot = new.pbui_snapshot
    if not snapshot then return end
    local ui = highlight.ui
    local word = snapshot.word
    local was = word and word.box
    local now = was and SnapNote.wordBox(ui, word)
    if now and snapshot.rect then
        snapshot.rect.x = snapshot.rect.x + now.x - was.x
        snapshot.rect.y = snapshot.rect.y + now.y - was.y
    end
    local w =
        { pos0 = new.pos0, pos1 = new.pos1, text = new.text and util.cleanupSelectedText(new.text) }
    local box = SnapNote.wordBox(ui, w)
    w.box = box and { x = box.x, y = box.y, w = box.w, h = box.h }
    snapshot.word = w
end
table.insert(Annotations.MOVED_HOOKS, followMove)

--- KOReader's page bookmark lookup, looking past screenshot notes (once per reader).
function SnapNote.install(ui)
    local bookmark = ui.bookmark
    if not bookmark then return end
    Patch.wrap(bookmark, "getDogearBookmarkIndex", function(original, self, pn_or_xp)
        local annotation = self.ui.annotation
        local all = annotation.annotations
        local others
        for i, candidate in ipairs(all) do
            if candidate.pbui_snapshot then
                if not others then
                    others = {}
                    for k = 1, i - 1 do
                        others[k] = all[k]
                    end
                end
            elseif others then
                table.insert(others, candidate)
            end
        end
        if not others then return original(self, pn_or_xp) end
        -- Asked of the list without them, the answer found again in the whole list
        annotation.annotations = others
        local ok, index = pcall(original, self, pn_or_xp)
        annotation.annotations = all
        if not ok then error(index) end
        return index and Annotations.indexOf(self.ui.highlight, others[index]) or nil
    end)
end

return SnapNote
