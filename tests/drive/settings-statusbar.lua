-- KOReader's status bar menus in the plugin's Settings: Status bar > Status bar items, and
-- Status bar > Configure items, which once crashed KOReader on the device: rows scrolled
-- partly off the bottom drew their dotted lines below the screen, which on the device is
-- the end of InkView's memory. Blitbuffer's setPixel doesn't check, so the plugin's own
-- pixel drawing must clip; checked here on a viewport, whose stray pixels would land in
-- the buffer around it.
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local Draw = require("pbui/base/draw")
    local parent = Blitbuffer.new(40, 40, Blitbuffer.TYPE_BB8)
    parent:fill(Blitbuffer.COLOR_WHITE)
    local view = parent:viewport(10, 10, 20, 20)
    Draw.dottedLine(view, -6, 25, 40, Blitbuffer.COLOR_BLACK) -- below
    Draw.dottedLine(view, -6, 5, 40, Blitbuffer.COLOR_BLACK) -- off both sides
    Draw.pixel(view, 25, 3, Blitbuffer.COLOR_BLACK)
    Draw.pixel(view, -1, 3, Blitbuffer.COLOR_BLACK)
    local stray = 0
    for y = 0, 39 do
        for x = 0, 39 do
            local inside = x >= 10 and x < 30 and y >= 10 and y < 30
            if not inside and parent:getPixel(x, y):getColor8().a ~= 0xFF then stray = stray + 1 end
        end
    end
    d.check(stray == 0, "no pixels drawn outside the buffer (" .. stray .. ")")
    d.check(
        view:getPixel(0, 5):getColor8().a == 0,
        "the dotted line inside it, dots where they'd be"
    )
    parent:free()

    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    d.tap(632, 840)
    d.tap(632, 60)
    d.wait(0.5)
    local panel = top()
    d.tap(panel.header.settings.x + 50, panel.header.settings.y + 50)
    d.wait(0.5)
    local s = top()
    d.check(s.name == "pbui_settings", "settings open")

    local function text(item)
        return item.text_func and item.text_func() or item.text
    end
    -- The Status bar item, wherever it is under the root's tabs
    local function find(items, wanted, depth)
        for _index, item in ipairs(items) do
            if text(item) == wanted then return item end
        end
        if depth == 0 then return end
        for _index, item in ipairs(items) do
            if item.sub_item_table then
                local found = find(item.sub_item_table, wanted, depth - 1)
                if found then return found end
            end
        end
    end
    local status = find(s.pages[1].items, "Status bar", 2)
    d.check(status ~= nil, "found Status bar")
    s:openPage(status)
    d.wait(0.5)
    d.shot("settings-statusbar")
    for _index, name in ipairs { "Status bar items", "Configure items" } do
        local item = find(s:page().items, name, 0)
        d.check(item ~= nil, "found " .. name)
        d.log("opening", name)
        s:openPage(item)
        d.wait(0.5)
        d.shot("settings-statusbar-" .. name:gsub(" ", "-"):lower())
        s:goToLevel(#s.pages - 1)
        d.wait(0.5)
    end
end
