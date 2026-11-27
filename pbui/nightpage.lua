--[[--
The book's page onto the screen in night mode, in C (Draw.blitFrom).

KOReader draws an EPUB page into a buffer of its own (CreDocument:drawCurrentView), then
copies it onto the screen. In night mode the screen's buffer is flagged inverted and the
page's isn't, and the device's KOReader (v2026.07.2) has no C path for a copy between the
two: it goes pixel by pixel in Lua, about a third of a second a page on the Era Color
(its log: "ReaderView took 347 ms"). KOReader's newer base has a C path for this, but
only between buffers of one type, and the page is RGB32 (or 8-bit grey) while the screen
is RGB24.

So drawCurrentView is given a stand-in for the screen whose blitFrom is Draw.blitFrom.
That's the only thing it does with the screen; anything else is passed through to it.
]]

local Draw = require("pbui/draw")

local NightPage = {}

function NightPage.install()
    local CreDocument = require("document/credocument")
    if CreDocument.pbui_night_page then return end
    CreDocument.pbui_night_page = true
    local own_draw = CreDocument.drawCurrentView
    NightPage.own_draw = own_draw
    CreDocument.drawCurrentView = function(doc, target, ...)
        if not (target and target.getInverse and target:getInverse() == 1) then
            return own_draw(doc, target, ...)
        end
        local screen = setmetatable({
            blitFrom = function(_, src, ...) return Draw.blitFrom(target, src, ...) end,
        }, {
            __index = function(_, k)
                local v = target[k]
                if type(v) ~= "function" then return v end
                return function(_, ...) return v(target, ...) end
            end,
        })
        return own_draw(doc, screen, ...)
    end
end

return NightPage
