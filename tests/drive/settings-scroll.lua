-- A settings page too long for the screen: page buttons scroll it a screenful at a time.
return function(d)
    local UIManager = require("ui/uimanager")
    local Settings = require("pbui/settings")
    local s = Settings:new{ ui = d.reader() }
    s:show()
    d.wait(0.5)
    -- Find a tab whose page doesn't fit
    local found
    for i = 1, #s:page().visible do
        local item = s:page().visible[i]
        if item.sub_item_table then
            s:openPage(item)
            d.wait(0.3)
            if s.page_buttons then found = item.text break end
            s:goToLevel(1)
            d.wait(0.3)
        end
    end
    d.check(found ~= nil, "a long page: " .. tostring(found))
    d.shot("settings-long")
    local b = s.page_buttons
    d.tap(b.down.x + 40, b.down.y + 40)
    d.wait(0.5)
    local offset = s:page().offset
    d.check(offset > 0, "down scrolled, to " .. offset)
    d.shot("settings-long-down")
    d.tap(b.up.x + 40, b.up.y + 40)
    d.wait(0.5)
    d.check(s:page().offset == 0, "up scrolled back")
    UIManager:close(s)
end
