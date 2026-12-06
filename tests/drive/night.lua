-- In night mode icons invert with everything else, as the theme has no dark icons.
return function(d)
    local Device = require("device")
    local UIManager = require("ui/uimanager")
    local Screen = Device.screen
    local was = G_reader_settings:isTrue("night_mode")
    if not was then
        UIManager:broadcastEvent(require("ui/event"):new("ToggleNightMode"))
        d.wait(0.5)
    end
    d.tap(632, 840)
    d.tap(632, 60)
    d.wait(0.5)
    d.shot("night-panel")
    -- The panel's background shows black; a white icon box would show as white squares.
    -- Sample around the gear's edges, which are background in the icon.
    local panel = UIManager._window_stack[#UIManager._window_stack].widget
    local r = panel.header.settings
    local bright = 0
    for _index, p in ipairs {
        { r.x + 3, r.y + 3 },
        { r.x + r.w - 4, r.y + 3 },
        { r.x + 3, r.y + r.h - 4 },
    } do
        -- What's shown is the buffer inverted
        local v = Screen.bb:getPixel(p[1], p[2]):getColor8().a
        if Screen.bb:getInverse() == 1 then v = 255 - v end
        bright = math.max(bright, v)
    end
    d.check(bright < 60, "the gear's corners show dark in night mode (" .. bright .. ")")
    panel:onClose()
    if not was then
        UIManager:broadcastEvent(require("ui/event"):new("ToggleNightMode"))
        d.wait(0.5)
    end
end
