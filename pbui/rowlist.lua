--[[--
A scrolling list of rows of one height, as the firmware's lists (the Contents screen's
contents and bookmarks): a dotted line under each row, page buttons and a bar when they
don't all fit, an optional rounded button along the bottom, and a message when there are
none. Painted and hit-tested only in sight, as a book's contents can run to thousands.
]]

local Geom = require("ui/geometry")

local DragScroll = require("pbui/dragscroll")
local Draw = require("pbui/draw")
local Overlay = require("pbui/overlay")
local PageButtons = require("pbui/pagebuttons")
local ScrollList = require("pbui/scrolllist")
local Theme = require("pbui/theme")

local dp = Theme.dp

local SIDE = 18     -- separatorSideOffset
local ROW = 54      -- defaultListItemHeight, before its line

local RowList = ScrollList.into({})
RowList.__index = RowList

--- rows(): the rows, each { ... }; paintRow(bb, row, rect, pressed_part); select(row, part);
--- part(row, pos, rect): which part of a row a tap is on ("row" if not given);
--- empty: { header, text } shown when there are none; first(): the row to start at;
--- button(): the text of a button along the bottom, between the page buttons, or nil;
--- press_button(): its action.
function RowList:new(o)
    o = setmetatable(o, self)
    return o
end

function RowList:layout(body)
    self.body = body
    self.row_h = dp(ROW) + Theme.line
    self.rows_cache = self.rows()
    if not self.scroll then
        self.scroll = DragScroll:new{
            area = function() return self.body end,
            -- Room after the last row for the page buttons, as the firmware's lists have
            height = function() return #self.rows_cache * self.row_h + PageButtons.height() end,
            redraw = function(mode) self.screen:redraw(self.body, mode) end,
        }
        local first = self.first and self.first() or 1
        -- The firmware's scrollToCurrentItem: the row at the top, as far as it goes
        self.scroll.offset = (first - 1) * self.row_h
    end
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
end

function RowList:fits()
    return #self.rows_cache * self.row_h <= self.body.h
end

function RowList:rowRect(i)
    local b = self.body
    return Geom:new{ x = 0, y = b.y + (i - 1) * self.row_h - self.scroll.offset, w = b.w, h = self.row_h }
end

function RowList:paintTo(bb)
    local b = self.body
    Draw.fill(bb, b.x, b.y, b.w, b.h, Theme.WHITE)
    if #self.rows_cache == 0 and self.empty then
        self:paintEmpty(bb, { { self.empty.header, true }, { self.empty.text, false } })
        return
    end
    -- Only the rows in sight: a book's contents can run to thousands
    local off, h = self.scroll.offset, self.row_h
    for i = math.max(1, math.floor(off / h) + 1), math.min(#self.rows_cache, math.ceil((b.h + off) / h)) do
        local row, r = self.rows_cache[i], self:rowRect(i)
        if r.y + r.h > b.y and r.y < b.y + b.h then
            local p = self.pressed
            self.paintRow(bb, row, r, p and p.i == i and p.part or nil)
            Draw.dottedLine(bb, dp(SIDE), r.y + r.h - Theme.line, r.w - 2 * dp(SIDE), Theme.BLACK)
        end
    end
    self:paintPager(bb, #self.rows_cache * self.row_h)
    self:paintButton(bb)
end

function RowList:buttonText()
    return self.button and self.button()
end

--- The rows again (after one opens or closes), the list where it was.
function RowList:refresh()
    self.rows_cache = self.rows()
    self.scroll.offset = self.scroll:clamp(self.scroll.offset)
    self.screen:redraw(self.body)
end

--- The control under pos (Overlay.control), if any: a page button, the button along the
--- bottom, or a row (its part; on the tap only).
function RowList:controlAt(pos)
    if self.scroll.dragging or not pos:intersectWith(self.body) then return nil end
    local c = self:pagerAt(pos) or self:buttonAt(pos, function() self.press_button() end)
    if c then return c end
    -- The row under pos, by its height
    local i = math.floor((pos.y - self.body.y + self.scroll.offset) / self.row_h) + 1
    local row = self.rows_cache[i]
    if not row then return nil end
    local r = self:rowRect(i)
    if not pos:intersectWith(r) then return nil end
    local part = self.part and self.part(row, pos, r) or "row"
    return Overlay.tapOnly(Overlay.control(self, "pressed", { i = i, part = part }, r, function() self.select(row, part) end))
end

return RowList
