--[[--
A screenshot note's files (snapnote.lua has the note itself):

- the full image: the page as KOReader draws it by day at full size, written with
  KOReader's writePNG into its screenshot folder (Screenshoter:getScreenshotDir) as
  `pbui-note_<book>_p<page>_<YYYY-MM-DD_HHMMSS>.png`: a file a reader sees is a note of
  this book's, from that page. In colour when there's colour on it (LodePNG writes a page
  without any as grey);
- the crop: the area cut from the same buffer, in KOReader's cache folder
  (cache/pbui-snapshots/, same name); made again from the full image if the cache is
  cleared (cropPath).

`s` below is a note's pbui_snapshot: { file = the full image's path, crop = the crop's
file name, rect = the area in the image's pixels, ... }.
]]

local DataStorage = require("datastorage")
local Device = require("device")
local RenderImage = require("ui/renderimage")
local Screenshoter = require("ui/widget/screenshoter")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local SnapFiles = {}

SnapFiles.CACHE_DIR = DataStorage:getDataDir() .. "/cache/pbui-snapshots"

-- A file name's part from the book's, safe on any file system
local function bookName(ui)
    local _, name = util.splitFilePathName(ui.document.file or "book")
    local base = util.splitFileNameSuffix(name)
    return (util.getSafeFilename(base):gsub("%s+", "_"))
end

local function screenshotDir(ui)
    if ui.screenshot then return ui.screenshot:getScreenshotDir() end
    return Screenshoter.default_dir
end

-- Written as KOReader's screenshots are (fb:shot)
local function writePNG(bb, path)
    bb:writePNG(path, Device:hasBGRFrameBuffer())
end

--- rect kept inside the page in page_bb (at least a pixel each way)
function SnapFiles.clamp(page_bb, rect)
    local iw, ih = page_bb:getWidth(), page_bb:getHeight()
    local x = math.max(0, math.min(iw - 1, rect.x))
    local y = math.max(0, math.min(ih - 1, rect.y))
    return {
        x = x,
        y = y,
        w = math.max(1, math.min(iw - x, rect.w)),
        h = math.max(1, math.min(ih - y, rect.h)),
    }
end

--- The full image and the crop of rect (clamped) written from page_bb, for page pageno.
--- Returns the screenshot's file fields { file, crop, rect, w, h }, or nil if they
--- couldn't be written. avoid: a file name not to take (an edit's old one, if made in the
--- same second).
function SnapFiles.write(ui, page_bb, rect, pageno, avoid)
    local stem = ("pbui-note_%s_p%d_%s"):format(
        bookName(ui),
        pageno or 0,
        os.date("%Y-%m-%d_%H%M%S")
    )
    local name = stem .. ".png"
    if name == avoid then name = stem .. "_2.png" end
    local dir = screenshotDir(ui)
    local file = dir .. "/" .. name
    if not (util.makePath(dir) and util.makePath(SnapFiles.CACHE_DIR)) then
        logger.warn("pbui: no folder for the screenshot", dir)
        return
    end
    local ok, err = pcall(writePNG, page_bb, file)
    if not ok then
        logger.warn("pbui: screenshot not written", file, err)
        return
    end
    local crop = page_bb:viewport(rect.x, rect.y, rect.w, rect.h)
    ok, err = pcall(writePNG, crop, SnapFiles.CACHE_DIR .. "/" .. name)
    if not ok then logger.warn("pbui: screenshot crop not written", err) end
    return {
        file = file,
        crop = name,
        rect = rect,
        w = page_bb:getWidth(),
        h = page_bb:getHeight(),
    }
end

--- The full image and the crop, removed
function SnapFiles.remove(s)
    if s.file then os.remove(s.file) end
    if s.crop then os.remove(SnapFiles.CACHE_DIR .. "/" .. s.crop) end
end

--- The crop's file, made again from the full image if it's gone; nil if neither is there.
function SnapFiles.cropPath(s)
    if not s then return end
    local path = SnapFiles.CACHE_DIR .. "/" .. s.crop
    if lfs.attributes(path, "mode") == "file" then return path end
    if lfs.attributes(s.file, "mode") ~= "file" or not util.makePath(SnapFiles.CACHE_DIR) then
        return
    end
    local image = RenderImage:renderImageFile(s.file)
    if not image then return end
    local r = s.rect
    local ok = pcall(writePNG, image:viewport(r.x, r.y, r.w, r.h), path)
    image:free()
    return ok and path or nil
end

return SnapFiles
