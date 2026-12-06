--[[--
The firmware's bookmark flag on a bookmarked page: the theme's bmk_flag, at its own size,
in the top-right corner, dp(7) in from the right (BookmarkFlag.qml, placed by
PageDecorator.qml). Below the plugin's status bar
while that's shown, which would otherwise be painted over it.

KOReader shows a bookmark with ReaderDogear, a small dog-ear sized to the page's margins.
Its view keeps painting the dog-ear and asking it for its refresh region (dogear.icon's
dimen), so the flag takes the dog-ear's place inside it rather than replacing the module.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")
local Screen = Device.screen

local Icons = require("pbui/base/icons")
local Patch = require("pbui/base/patch")
local Theme = require("pbui/base/theme")

local Flag = Widget:extend {
    page_lines = nil, -- the plugin's PageLines, for the status bar's height
}

function Flag:getSize()
    return Icons.widget("bmk_flag"):getSize()
end

function Flag:paintTo(bb, x, y)
    local icon = Icons.widget("bmk_flag")
    local size = icon:getSize()
    self.dimen = Geom:new {
        x = x + Screen:getWidth() - Theme.dp(7) - size.w,
        y = y + self.page_lines:topHeight(),
        w = size.w,
        h = size.h,
    }
    icon:paintTo(bb, self.dimen.x, self.dimen.y)
end

-- The icon is the theme's, shared (Icons.widget): never freed here
function Flag:free() end

local BookmarkFlag = {}

--- Puts the flag in KOReader's dog-ear. Without the theme's icon, the dog-ear stays.
function BookmarkFlag.install(dogear, page_lines)
    if not dogear or not Icons.widget("bmk_flag") then return end
    local flag = Flag:new { page_lines = page_lines }
    flag.dimen = Geom:new { x = 0, y = 0, w = 0, h = 0 }
    local function use(d)
        if d[1] and d[1] ~= flag then d[1]:free() end
        d[1], d.icon = flag, flag
    end
    -- Sized to the margins, offset by crengine's header: neither applies to the flag
    Patch.replace(dogear, "setupDogear", use)
    Patch.replace(dogear, "updateDogearOffset", function() end)
    Patch.replace(dogear, "resetLayout", function() end)
    use(dogear)
end

return BookmarkFlag
