--[[--
Sizes, fonts and colours from PocketBook's own reader, in the firmware's dp (dp(56) is the same
physical size on every device).
Detail: SilverBullet Projects/pbui/Structure (Theme and icons)
]]

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local InkView = require("pbui/base/inkview")
local Screen = Device.screen
local TextWidget = require("ui/widget/textwidget")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Theme = {}

-- The system's scale factor, for when InkView can't tell us: the firmware's usual one
local DEFAULT_SCALE_FACTOR = 1.16

local function inkviewScale()
    local inkview = InkView.load(
        "screen scale",
        [[
        int get_screen_dpi();
        double get_screen_scale_factor();
    ]]
    )
    if inkview then return inkview.get_screen_dpi() * inkview.get_screen_scale_factor() / 160 end
end

Theme.dp_scale = inkviewScale() or Screen:getDPI() * DEFAULT_SCALE_FACTOR / 160

function Theme.dp(v)
    return math.floor(v * Theme.dp_scale + 0.5)
end

-- The density the theme's bitmap icons are drawn at, in pixels a dp (300 dpi at the
-- default scale factor); icons.lua scales them from it
Theme.ICON_DP_SCALE = 300 * DEFAULT_SCALE_FACTOR / 160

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
-- Font:getFace() only loads a font outside KOReader's own fonts folder from the folders it
-- lists, and on a PocketBook it lists /ebrmain/fonts only with "Enable system fonts" on
-- (KOReader's system_fonts setting). Set when the firmware's font is there but KOReader
-- can't load it for that; systemfonts.lua offers to turn it on.
Theme.needs_system_fonts = false
-- The system font as one of KOReader's regular and bold pairs (Font.bold_font_variant,
-- there for other code to complete): a face of Roboto-Bold then counts as real bold, so
-- letters it lacks (Arabic, say) come from their fallback font's bold, as with the stock
-- reader's bold: true on its default font (FontStyles.qml's fontBodyBold). Before
-- findFont loads any face, as KOReader marks a face bold when it first loads it.
for _index, dir in ipairs(font_dirs) do
    local regular, bold = dir .. "/Roboto-Regular.ttf", dir .. "/Roboto-Bold.ttf"
    Font.bold_font_variant[regular] = bold
    Font.regular_font_variant[bold] = regular
end
local function findFont(file, fallback)
    for _index, dir in ipairs(font_dirs) do
        local path = dir .. "/" .. file
        if lfs.attributes(path, "mode") == "file" then
            if Font:getFace(path, 12) then return path end
            logger.info("pbui: KOReader can't load", path)
            if dir == font_dirs[1] then Theme.needs_system_fonts = true end
        end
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

function Theme.facePoints(points, bold)
    local key = points .. (bold and "/bold" or "")
    if not faces[key] then
        local pixels = Theme.pointsToPixels(points)
        faces[key] = Font:getFace(
            bold and Theme.font_bold or Theme.font_regular,
            (pixels - 0.5) / size_scale
        )
    end
    return faces[key]
end

--- A face for text of the given size in points in a font file (a face of a collection
--- with index).
function Theme.faceFile(file, points, index)
    local key = file .. "|" .. (index or 0) .. "|" .. points
    if not faces[key] then
        local pixels = Theme.pointsToPixels(points)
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

function Theme.faceLineHeight(face)
    local h = line_heights[face]
    if not h then
        local tw = TextWidget:new { text = "Ag", face = face }
        h = tw:getSize().h
        tw:free()
        line_heights[face] = h
    end
    return h
end

function Theme.lineHeight(style)
    return Theme.faceLineHeight(Theme.face(style))
end

-- Sizes from the firmware's QML (common-resources/global_values.js and the menu's files)
Theme.line = 1 -- minimalLineHeight: separators, panel edges
Theme.status_bar_height = dp(56) -- the system's status bar (not in the reader's QML)
-- Where the status bar's clock starts: where the system panel's date does (PanelHeader.qml:
-- leftMargin 20, then 6, design px), so the time doesn't jump when the panel opens over
-- the status bar. The firmware's own status bar has its clock about 4 px further right
-- (15.6 dp), but its panel can't be moved, so pbui's status bar follows the panel
Theme.status_bar_inset = Theme.fromDesign(20) + Theme.fromDesign(6)
Theme.header_height = dp(56) + 1 -- headerHeight
Theme.pager_height = dp(42) -- defaultPagerHeight
Theme.status_bar_height_panel = dp(55.46) -- the shared controls' defaultAppHeaderHeight
-- The theme's toolbar icons: 110 px at ICON_DP_SCALE
Theme.icon_size = dp(50.57)

--- An icon at x in the shared controls' header (AppHeader.qml) whose top is y: centred
--- over the header and its line below, as the firmware's back button is.
function Theme.headerIconRect(x, y)
    local icon = Theme.icon_size
    local h = Theme.status_bar_height_panel + Theme.line
    return Geom:new { x = x, y = y + math.floor((h - icon) / 2 + 0.5), w = icon, h = icon }
end

Theme.WHITE = Blitbuffer.COLOR_WHITE
Theme.BLACK = Blitbuffer.COLOR_BLACK
Theme.GREY = Blitbuffer.gray(0.5) -- disabled controls (#808080)

-- Remeasure fonts and sizes after the screen changes (rotation keeps dpi, so only faces)
function Theme.reset()
    faces = {}
    line_heights = {}
end

return Theme
