--[[--
The firmware's bookmark flag on a bookmarked page, in ReaderDogear's place inside it.
Reproduces BookmarkFlag.qml, PageDecorator.qml; capture `reading-page-bookmarked`.
The view keeps painting the dog-ear and asking it for its refresh region, so it isn't replaced.
Detail: SilverBullet Projects/pbui/Stock reader (Reading page)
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
