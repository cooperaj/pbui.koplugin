--[[--
Icons from the system theme, by the firmware's names ("back", "search_inv"...).

On the device they come from the theme itself through InkView's GetResource(), as the
firmware's apps load them. Elsewhere they come from the PNGs in Theme.device_dir (see
theme.lua). Icons the theme doesn't have are SVGs in the plugin's icons folder.

The theme's bitmaps are drawn at Theme.ICON_DP_SCALE and scaled to the screen's. Whether
every model's theme draws them at that density is unchecked.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local ImageWidget = require("ui/widget/imagewidget")
local InkView = require("pbui/base/inkview")
local ffi = require("ffi")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Theme = require("pbui/base/theme")

local Icons = {}

local plugin_dir = debug.getinfo(1, "S").source:match("^@(.*)/pbui/base/[^/]*$") or "."
local png_dir = Theme.device_dir .. "/icons/png"

local function getInkView()
    return InkView.load(
        "theme icons",
        [[
        typedef struct pbui_ibitmap_s {
            unsigned short width;
            unsigned short height;
            unsigned short depth;
            unsigned short scanline;
            unsigned char data[];
        } pbui_ibitmap;
        pbui_ibitmap *GetResource(const char *name, const pbui_ibitmap *deflt);
        void free(void *ptr);
    ]],
        { "GetResource" }
    )
end

-- An ibitmap as a greyscale blitbuffer, transparent pixels white. setPixel is safe here:
-- the buffer is the icon's own, exactly its size (draw.lua's pitfall 1 is about the
-- screen's). Grey levels (1, 2, 4 or
-- 8 bits, high bits first) or colour (24-bit RGB, 32-bit RGBA); bit 15 of depth means a
-- 1-bit mask follows the pixels. As PBookOrbit's ThemeImageProvider reads them.
local function fromIBitmap(bmp)
    local depth = bit.band(bmp.depth, 0xff)
    local has_mask = bit.band(bmp.depth, 0x8000) ~= 0
    local w, h, scanline = bmp.width, bmp.height, bmp.scanline
    local known = depth == 1 or depth == 2 or depth == 4 or depth == 8 or depth == 24 or depth == 32
    local min_scanline = math.floor((w * depth + 7) / 8)
    if
        not known
        or w == 0
        or h == 0
        or w > 4096
        or h > 4096
        or scanline < min_scanline
        or scanline > min_scanline + 8
    then
        return nil -- a resource that isn't an image
    end
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    -- Written straight into the new buffer's bytes (8-bit grey, unturned, unflagged): a
    -- setPixel and a Color8 a pixel made opening a screen slow on the device
    local out, stride = ffi.cast("uint8_t *", bb.data), bb.stride
    local mask_scanline = math.floor((w + 7) / 8)
    local mask = bmp.data + h * scanline
    for y = 0, h - 1 do
        local row = bmp.data + scanline * y
        local out_row = out + stride * y
        for x = 0, w - 1 do
            local grey
            if depth <= 8 then
                local bit_offset = x * depth
                local value = bit.band(
                    bit.rshift(row[math.floor(bit_offset / 8)], 8 - depth - bit_offset % 8),
                    bit.lshift(1, depth) - 1
                )
                grey = math.floor(value * 255 / (bit.lshift(1, depth) - 1))
            else
                local n = depth / 8
                local r, g, b = row[x * n], row[x * n + 1], row[x * n + 2]
                grey = math.floor(0.299 * r + 0.587 * g + 0.114 * b + 0.5)
            end
            if
                has_mask
                and bit.band(
                        bit.rshift(mask[mask_scanline * y + math.floor(x / 8)], 7 - x % 8),
                        1
                    )
                    == 0
            then
                grey = 255
            end
            out_row[x] = grey
        end
    end
    return bb
end

local cache = {}

local function load(name)
    local inkview = getInkView()
    if inkview then
        local bmp = inkview.GetResource(name, nil)
        if bmp ~= nil then
            local bb = fromIBitmap(bmp)
            ffi.C.free(bmp)
            if bb then return { image = bb } end
        end
    end
    local png = png_dir .. "/" .. name .. ".png"
    if lfs.attributes(png, "mode") == "file" then return { file = png } end
    local svg = plugin_dir .. "/icons/" .. name .. ".svg"
    if lfs.attributes(svg, "mode") == "file" then return { file = svg, svg = true } end
    logger.warn("pbui: no icon", name)
    return false
end

local widgets = {}

-- Bytes a pixel, for the types turned a byte at a time
local BYTES = {
    [Blitbuffer.TYPE_BB8] = 1,
    [Blitbuffer.TYPE_BB8A] = 2,
    [Blitbuffer.TYPE_BBRGB16] = 2,
    [Blitbuffer.TYPE_BBRGB24] = 3,
    [Blitbuffer.TYPE_BBRGB32] = 4,
}

--- The icon's size, or w x h (an icon_size square by default) if there's no such icon.
function Icons.size(name, w, h)
    local icon = Icons.widget(name)
    if icon then return icon:getSize() end
    w = w or Theme.icon_size
    return Geom:new { w = w, h = h or w }
end

--- An ImageWidget for the icon, or nil if there's no such icon. Widgets are kept and
-- shared, so the icon is only loaded and scaled once: don't free them.
-- SVGs are drawn at their own size, in pixels at Theme.ICON_DP_SCALE; give w and h to
-- override.
function Icons.widget(name, w, h)
    local key = name .. "|" .. tostring(w) .. "|" .. tostring(h)
    if widgets[key] ~= nil then return widgets[key] or nil end
    if cache[name] == nil then cache[name] = load(name) end
    local icon = cache[name]
    if not icon then
        widgets[key] = false
        return nil
    end
    local scale = Theme.dp_scale / Theme.ICON_DP_SCALE
    local widget
    if icon.image then
        widget = ImageWidget:new {
            image = icon.image,
            image_disposable = false,
            -- Icons invert with the rest of the screen in night mode, as KOReader's do
            -- (ImageWidget keeps pictures' own colours otherwise)
            original_in_nightmode = false,
            scale_factor = math.abs(scale - 1) > 0.01 and scale or nil,
        }
    else
        widget = ImageWidget:new {
            file = icon.file,
            alpha = true,
            original_in_nightmode = false,
            width = w,
            height = h,
            scale_factor = (not w and math.abs(scale - 1) > 0.01) and scale or nil,
        }
    end
    -- Load and scale it now, not on its first paint
    widget:getSize()
    widgets[key] = widget
    return widget
end

local inverted = {}

--- The icon with its colours inverted, as the firmware's image://resource_inv/ gives them:
--- white on black, for icons on a black row.
---
--- Made once, in a greyscale buffer of its own, rather than drawn on the screen and then
--- inverted there: on the device, inverting a region of the screen's buffer left its last
--- column partly un-inverted, a dotted line beside the icon (see draw.lua, "Two device
--- pitfalls", 2). Inverting this small 8-bit buffer is reliable everywhere.
--- The icon goes on white first: the theme's icons have transparent backgrounds, and
--- inverted as they are, their black strokes would be lost on the black they're drawn on.
function Icons.invertedWidget(name)
    if inverted[name] ~= nil then return inverted[name] or nil end
    local icon = Icons.widget(name)
    if not icon then
        inverted[name] = false
        return nil
    end
    local size = icon:getSize()
    local bb = Blitbuffer.new(size.w, size.h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    icon:paintTo(bb, 0, 0)
    bb:invertRect(0, 0, size.w, size.h)
    inverted[name] = ImageWidget:new {
        image = bb,
        image_disposable = false,
        original_in_nightmode = false,
    }
    inverted[name]:getSize()
    return inverted[name]
end

local transformed = {}

--- The icon turned, as QML's Image turns it with rotation and mirror: `turn` is a number of
--- quarter turns clockwise (Qt's positive rotation), applied after `mirror` flips it left to
--- right. The selection's handles and the popup's pointer are the theme's icons, turned to
--- face each way.
---
--- Copied pixel by pixel into a buffer of its own, of the icon's own type so transparency
--- is kept. setPixel is safe here: both buffers are the icon's (draw.lua's pitfall 1 is
--- about the screen's).
function Icons.turnedWidget(name, turn, mirror)
    turn = (turn or 0) % 4
    local key = name .. "|" .. turn .. "|" .. tostring(mirror)
    if transformed[key] ~= nil then return transformed[key] or nil end
    local icon = Icons.widget(name)
    if not icon then
        transformed[key] = false
        return nil
    end
    icon:getSize()
    local src = icon._bb
    local w, h = src:getWidth(), src:getHeight()
    local turned_w, turned_h = w, h
    if turn % 2 == 1 then
        turned_w, turned_h = h, w
    end
    local bb = Blitbuffer.new(turned_w, turned_h, src:getType())
    local function place(x, y)
        local mirrored_x = mirror and (w - 1 - x) or x
        if turn == 0 then
            return mirrored_x, y
        elseif turn == 1 then
            return h - 1 - y, mirrored_x
        elseif turn == 2 then
            return w - 1 - mirrored_x, h - 1 - y
        else
            return y, w - 1 - mirrored_x
        end
    end
    local bytes_per_pixel = BYTES[src:getType()]
    if bytes_per_pixel and src:getRotation() == 0 and src:getInverse() == 0 then
        -- Byte for byte, as stored: getPixel and setPixel a pixel were slow on the device
        local src_data, dst_data = ffi.cast("uint8_t *", src.data), ffi.cast("uint8_t *", bb.data)
        local src_stride, dst_stride = src.stride, bb.stride
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local dx, dy = place(x, y)
                local s, d =
                    src_data + y * src_stride + x * bytes_per_pixel,
                    dst_data + dy * dst_stride + dx * bytes_per_pixel
                for k = 0, bytes_per_pixel - 1 do
                    d[k] = s[k]
                end
            end
        end
    else
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local dx, dy = place(x, y)
                bb:setPixel(dx, dy, src:getPixel(x, y))
            end
        end
    end
    transformed[key] = ImageWidget:new {
        image = bb,
        image_disposable = false,
        alpha = true,
        original_in_nightmode = false,
    }
    transformed[key]:getSize()
    return transformed[key]
end

return Icons
