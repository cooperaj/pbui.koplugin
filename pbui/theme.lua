--[[--
Sizes, fonts and colours from PocketBook's own reader.

Sizes are in the firmware's dp: dp(56) is the same physical size on every device. On the
device the scale comes from InkView, as the firmware's Qt apps compute it (screen dpi x
the system's scale factor / 160); elsewhere, as in the emulator, it assumes an Era Color
(300 dpi x 1.16 / 160 = 2.175). To convert a pixel measurement from an Era Color capture,
use Theme.fromEraPx.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local InkView = require("pbui/inkview")
local Font = require("ui/font")
local Screen = Device.screen
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Theme = {}

-- The Era Color's, for when InkView can't tell us
local DEFAULT_SCALE_FACTOR = 1.16

local function inkviewScale()
    local iv = InkView.load("screen scale", [[
        int get_screen_dpi();
        double get_screen_scale_factor();
    ]], { "get_screen_dpi", "get_screen_scale_factor" })
    if iv then return iv.get_screen_dpi() * iv.get_screen_scale_factor() / 160 end
end

Theme.dp_scale = inkviewScale() or Screen:getDPI() * DEFAULT_SCALE_FACTOR / 160

function Theme.dp(v)
    return math.floor(v * Theme.dp_scale + 0.5)
end

-- The Era Color's scale, at which the firmware's captures were measured
Theme.ERA_DP_SCALE = 300 * DEFAULT_SCALE_FACTOR / 160

--- Pixels here for px pixels on an Era Color capture, and at least min (default 1)
function Theme.fromEraPx(px, min)
    return math.max(min or 1, math.floor(px * Theme.dp_scale / Theme.ERA_DP_SCALE + 0.5))
end

local dp = Theme.dp

--- A size from the firmware's 300 dpi designs, in design pixels (Global.pixelsFromDesign()
--- in its shared controls, which give most of their sizes this way).
function Theme.fromDesign(px)
    return dp(px * 160 / 300)
end

-- The firmware's type scale, in points (its FontStyles), as PBookOrbit found them
Theme.font_size = {
    heading = 13.44,
    body_large = 9.6,
    body = 8.16,
    body_small = 7.2,
    text_in_icons = 6,
}

-- Qt's points on the device: dp_scale x 160 pixels per inch, 72 points to an inch
function Theme.pointsToPixels(pt)
    return math.floor(pt * Theme.dp_scale * 160 / 72 + 0.5)
end

-- Off the device, where the firmware's files are: what pocketbook-kit's `pb device import`
-- saves, or $PBUI_DEVICE_DIR
Theme.device_dir = os.getenv("PBUI_DEVICE_DIR")
    or (os.getenv("HOME") or "") .. "/.local/share/pocketbook-kit/device"

-- The system font. The device has it in /ebrmain/fonts; elsewhere, the copy in
-- Theme.device_dir. KOReader's Noto Sans otherwise.
local font_dirs = {
    "/ebrmain/fonts",
    Theme.device_dir .. "/system/fonts",
}
local function findFont(file, fallback)
    for _, dir in ipairs(font_dirs) do
        local path = dir .. "/" .. file
        if lfs.attributes(path, "mode") == "file" then return path end
    end
    logger.info("pbui: no", file, "found, using", fallback)
    return fallback
end
Theme.font_regular = findFont("Roboto-Regular.ttf", "NotoSans-Regular.ttf")
Theme.font_bold = findFont("Roboto-Bold.ttf", "NotoSans-Bold.ttf")
Theme.font_italic = findFont("Roboto-Italic.ttf", "NotoSans-Italic.ttf")

-- Font:getFace() scales the size it's given by Screen:scaleBySize(), so ask for the size
-- that comes out at the pixel size we want
local size_scale = Screen:scaleBySize(1000000) / 1000000
local faces = {}

--- A face for text of the given size in points, optionally bold.
function Theme.facePoints(pt, bold)
    local key = pt .. (bold and "/bold" or "")
    if not faces[key] then
        local pixels = Theme.pointsToPixels(pt)
        faces[key] = Font:getFace(bold and Theme.font_bold or Theme.font_regular, (pixels - 0.5) / size_scale)
    end
    return faces[key]
end

--- A face for text of the given size in points in a font file (a face of a collection
--- with index).
function Theme.faceFile(file, pt, index)
    local key = file .. "|" .. (index or 0) .. "|" .. pt
    if not faces[key] then
        local pixels = Theme.pointsToPixels(pt)
        faces[key] = Font:getFace(file, (pixels - 0.5) / size_scale, index)
    end
    return faces[key]
end

--- A face for text in the given style ("body", "body_small"...), optionally bold.
function Theme.face(style, bold)
    return Theme.facePoints(Theme.font_size[style], bold)
end

-- Line heights, by face. A TextWidget's height comes from its face alone, and these are
-- asked for while painting, so each is measured once
local line_heights = {}

--- The height of a line of text in the face.
function Theme.faceLineHeight(face)
    local h = line_heights[face]
    if not h then
        local TextWidget = require("ui/widget/textwidget")
        local tw = TextWidget:new{ text = "Ag", face = face }
        h = tw:getSize().h
        tw:free()
        line_heights[face] = h
    end
    return h
end

--- The height of a line of text in the given style.
function Theme.lineHeight(style)
    return Theme.faceLineHeight(Theme.face(style))
end

-- Sizes from the firmware's QML (common-resources/global_values.js and the menu's files)
Theme.line = 1                         -- minimalLineHeight: separators, panel edges
Theme.status_bar_height = dp(56)       -- the system's status bar (not in the reader's QML)
Theme.header_height = dp(56) + 1       -- headerHeight
Theme.pager_height = dp(42)            -- defaultPagerHeight
Theme.status_bar_height_panel = dp(55.46) -- the shared controls' defaultAppHeaderHeight
-- The theme's toolbar icons are 110 px at the Era Color's scale (see icons.lua)
Theme.icon_size = math.floor(110 * Theme.dp_scale / Theme.ERA_DP_SCALE + 0.5)

Theme.WHITE = Blitbuffer.COLOR_WHITE
Theme.BLACK = Blitbuffer.COLOR_BLACK
Theme.GREY = Blitbuffer.gray(0.5)      -- disabled controls (#808080)

-- Remeasure fonts and sizes after the screen changes (rotation keeps dpi, so only faces)
function Theme.reset()
    faces = {}
    line_heights = {}
end

return Theme
