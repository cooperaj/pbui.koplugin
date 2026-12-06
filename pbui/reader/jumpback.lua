--[[--
The firmware's way back to where you were (reader-qml/qml/BackFromLink.qml, placed by
PageDecorator.qml; the `stock-jump-back` capture): after a jump away (a link, a search, the
contents), and after turning several pages quickly, two buttons at the bottom left of the
page: ↶ (up_folder) and the page to go back to, and ×.

- dp(5.87) from the left and bottom; dp(46) high. The page's button: up_folder dp(4) in,
  the number in BodyL dp(4) after it, dp(15) wider than both; ×, square, dp(5.87) after it.
  Each a 3 px black border (6 px while pressed; × inverted) over the page whitened (60 %).
- ↶ goes back there; × forgets it.

Through KOReader: the places to go back to come from KOReader's location stack
(ReaderLink), which links, search, the contents and go-to-page already add to. Once the
buttons show, they keep the place they first showed, as the firmware's do, until ↶ goes
back there (KOReader's RestoreBookLocation, the stack cleared down to it), × forgets it
(the stack cleared), or the page is that place again; jumps and turns meanwhile don't
change it. They don't show during a search (the firmware hides them while one's on).

The firmware also offers the way back after quick page turns; how quick it means isn't in
its QML. Here, QUICK_TURNS turns each within QUICK_GAP seconds of the last add the page they
started from.
]]

local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local Screen = Device.screen

local Draw = require("pbui/base/draw")
local Event = require("ui/event")
local Icons = require("pbui/base/icons")
local Options = require("pbui/base/options")
local Patch = require("pbui/base/patch")
local Theme = require("pbui/base/theme")

local dp = Theme.dp

local JumpBack = {
    QUICK_TURNS = 3,
    QUICK_GAP = 1.5, -- seconds
}

-- The page a location in KOReader's stack is on
local function locationPage(ui, loc)
    if not loc then return nil end
    if ui.rolling then return loc.xpointer and ui.document:getPageFromXPointer(loc.xpointer) end
    return loc[1] and loc[1].page
end

--- The page to go back to, or nil when there's none to show. The first place shown is kept
--- (state.anchor) until it's used or dismissed
local function target(ui)
    local state = ui.pbui.state.jumpback or {}
    ui.pbui.state.jumpback = state
    local link = ui.link
    if not state.anchor then
        if not (link and link.location_stack and #link.location_stack > 0) then return nil end
        local top = link.location_stack[#link.location_stack]
        local page = locationPage(ui, top)
        if not page or page == ui:getCurrentPage() then return nil end
        state.anchor, state.anchor_page = top, page
    end
    -- Back there by any way: done with
    if state.anchor_page == ui:getCurrentPage() then
        JumpBack.forget(ui)
        return nil
    end
    if ui.pbui.state.search then return nil end
    return state.anchor_page
end

--- Forgets the place kept, and KOReader's stack down to it (all of it with clear)
function JumpBack.forget(ui, clear)
    local state = ui.pbui.state.jumpback or {}
    local stack = ui.link and ui.link.location_stack
    if clear then
        ui.link:onClearLocationStack()
    elseif stack and state.anchor then
        for i = #stack, 1, -1 do
            local loc = table.remove(stack)
            if loc == state.anchor or i == 1 then break end
        end
    end
    state.anchor, state.anchor_page = nil, nil
end

--- The page as the page counter (pagelines.lua) would show it there: with the book's own page
--- numbers on, the last of them on that page, or the one before if none starts on it
--- (KOReader's getPageMapCurrentPageLabel for the page shown); otherwise its number
function JumpBack.label(ui, page)
    if ui.rolling and Options.pageLabels(ui) then
        local label
        for _index, entry in ipairs(ui.document:getPageMap() or {}) do
            if entry.page > page then break end
            label = entry.label
        end
        if label then return ui.pagemap:cleanPageLabel(label) end
    end
    return tostring(page)
end

-- Where the buttons go, for the page's label
local function layout(text)
    local h = dp(46)
    local face = Theme.face("body_large")
    local icon_w = Icons.size("up_folder", dp(24)).w
    local text_w = Draw.textWidth(text, face)
    local y = Screen:getHeight() - dp(5.87) - h
    -- As back_link_container: the icon and the number, dp(15) to spare
    local back =
        Geom:new { x = dp(5.87), y = y, w = math.floor(icon_w + text_w + dp(15) + 0.5), h = h }
    local close = Geom:new { x = back.x + back.w + dp(5.87), y = y, w = h, h = h }
    return { back = back, close = close, text = text, face = face, icon_w = icon_w }
end

function JumpBack.paint(ui, bb)
    local page = target(ui)
    local state = ui.pbui.state.jumpback or {}
    ui.pbui.state.jumpback = state
    if not page then
        state.layout = nil
        return
    end
    -- Labelled once, when it's first shown: the place is kept, so is what it says
    if state.label_for ~= page then
        state.label_for, state.label = page, JumpBack.label(ui, page)
    end
    -- Laid out again only for a new label, or the screen turned
    local placement = state.layout
    if
        not (
            placement
            and placement.text == state.label
            and placement.screen_h == Screen:getHeight()
        )
    then
        placement = layout(state.label)
        placement.screen_h = Screen:getHeight()
        state.layout = placement
    end
    -- BackFromLink.qml's border_width, in pixels
    local thin = 3
    for _index, r in ipairs { placement.back, placement.close } do
        Draw.lighten(bb, r.x, r.y, r.w, r.h, 0.6)
    end
    -- ↶ and the page, then the borders over them (the theme's icon may be taller than the
    -- button, with a background of its own)
    local back_rect, close_rect = placement.back, placement.close
    local wide = state.pressed == "back" and 2 * thin or thin
    Draw.iconClipped(
        bb,
        "up_folder",
        Geom:new {
            x = back_rect.x + dp(4),
            y = back_rect.y + thin,
            w = placement.icon_w,
            h = back_rect.h - 2 * thin,
        }
    )
    Draw.text(
        bb,
        placement.text,
        placement.face,
        Geom:new {
            x = back_rect.x + dp(4) + placement.icon_w + dp(4),
            y = back_rect.y + thin,
            w = back_rect.w - (dp(4) + placement.icon_w + dp(4)) - thin,
            h = back_rect.h - 2 * thin,
        },
        "left"
    )
    Draw.iconClipped(
        bb,
        state.pressed == "close" and "close_inv" or "close",
        Geom:new {
            x = close_rect.x + thin,
            y = close_rect.y + thin,
            w = close_rect.w - 2 * thin,
            h = close_rect.h - 2 * thin,
        }
    )
    bb:paintBorder(back_rect.x, back_rect.y, back_rect.w, back_rect.h, wide, Theme.BLACK)
    bb:paintBorder(close_rect.x, close_rect.y, close_rect.w, close_rect.h, thin, Theme.BLACK)
end

--- A tap: on ↶ or × (true), or elsewhere (false, for the rest of the reader)
function JumpBack.onTap(ui, ges)
    local state = ui.pbui.state.jumpback
    local placement = state and state.layout
    if not placement then return false end
    local which = ges.pos:intersectWith(placement.back) and "back"
        or ges.pos:intersectWith(placement.close) and "close"
    if not which then return false end
    local dialog = ui.view.dialog
    state.pressed = which
    UIManager:setDirty(dialog, function()
        return "fast", placement.back:combine(placement.close)
    end)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.1, function()
        state.pressed = nil
        if which == "back" then
            local place = state.anchor
            JumpBack.forget(ui)
            if place then ui:handleEvent(Event:new("RestoreBookLocation", place)) end
        else
            JumpBack.forget(ui, true)
        end
        UIManager:setDirty(dialog, "ui", placement.back:combine(placement.close))
    end)
    return true
end

--- After each page change: quick turns in a row add the page they started from
function JumpBack.onPageUpdate(ui, page)
    local state = ui.pbui.state.jumpback or {}
    ui.pbui.state.jumpback = state
    local now = time.now()
    local single = state.page and math.abs(page - state.page) <= 2
    local quick = state.last and time.to_s(now - state.last) <= JumpBack.QUICK_GAP
    if single and quick and state.streak then
        state.streak.count = state.streak.count + 1
    else
        state.streak = { count = 1, from = state.location, from_page = state.page }
    end
    local streak = state.streak
    if
        streak.count >= JumpBack.QUICK_TURNS
        and not streak.added
        and streak.from
        and streak.from_page ~= page
    then
        local stack = ui.link.location_stack
        local top = stack and stack[#stack]
        if not (top and locationPage(ui, top) == streak.from_page) then
            ui.link:addCurrentLocationToStack(streak.from)
        end
        streak.added = true
    end
    state.last = now
    state.page = page
    -- The page's own place: when KOReader announces the page, its location may still be
    -- the one before
    if ui.rolling then
        state.location = { xpointer = ui.document:getPageXPointer(page) }
    else
        state.location = ui.link:getCurrentLocation()
    end
end

--- Drawn after the page's own decorations (pagelines.lua): KOReader paints its view modules in
--- no set order (pairs), and the page counter's white strip would otherwise cover them
--- some of the time
function JumpBack.install(ui, page_lines)
    Patch.wrap(page_lines, "paintTo", function(original, p, bb, x, y)
        original(p, bb, x, y)
        JumpBack.paint(ui, bb)
    end)
end

return JumpBack
