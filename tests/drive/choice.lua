-- A setting with a few values opens the firmware's choice popup beside its row.
return function(d)
    local UIManager = require("ui/uimanager")
    local SettingsScreen = require("pbui/reader/settingsscreen")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local s = SettingsScreen:new { ui = d.reader() }
    s:show()
    d.wait(0.5)

    -- Look two pages down for a row whose page is all radio items
    local function isChoice(item)
        local sub = item.sub_item_table_func and item.sub_item_table_func() or item.sub_item_table
        if not sub or #sub == 0 or #sub > 8 then return false end
        for _index, i in ipairs(sub) do
            if not i.radio or i.sub_item_table or i.sub_item_table_func then return false end
        end
        return true
    end
    local found
    for _index, tab in ipairs(s:page().visible) do
        if tab.sub_item_table and not found then
            s:openPage(tab)
            d.wait(0.2)
            for _index, item in ipairs(s:page().visible) do
                if
                    not found
                    and (item.sub_item_table or item.sub_item_table_func)
                    and not isChoice(item)
                then
                    s:openPage(item)
                    d.wait(0.2)
                    for _index, sub in ipairs(s:page().visible) do
                        if not found and isChoice(sub) then found = sub end
                    end
                    if not found then
                        s:goToLevel(2)
                        d.wait(0.2)
                    end
                end
            end
            if not found then
                s:goToLevel(1)
                d.wait(0.2)
            end
        end
    end
    d.check(found ~= nil, "a choice row: " .. tostring(found and (found.text or found.text_func())))

    local row
    for _index, r in ipairs(s:rowRects()) do
        if r.item == found then row = r end
    end
    d.check(row ~= nil, "it's on screen")
    d.tap(400, row.rect.y + 50)
    d.wait(0.5)
    local choice = top()
    d.check(choice.name == "pbui_choice", "it opened the choice popup")
    d.shot("choice")

    local was
    for i, c in ipairs(choice.choices) do
        if c.checked then was = i end
    end
    local other = was == 1 and 2 or 1
    local r = choice:itemRect(other)
    -- A row's pixels: its first and last in, the next one out (half open, as a row always was)
    local Geom = require("ui/geometry")
    local function at(x, y)
        local t = choice:targetAt(Geom:new { x = x, y = y, w = 0, h = 0 })
        return t and t.id
    end
    d.check(at(r.x, r.y) == other and at(r.x + r.w - 1, r.y + r.h - 1) == other, "a row's edges")
    d.check(at(r.x - 1, r.y) == nil and at(r.x + r.w, r.y) == nil, "and the pixels past them")
    -- Shown pressed as the finger comes down, as before it is lifted
    d.touch(r.x + 100, r.y + 30)
    d.check(choice.pressed == other, "touching a row presses it")
    d.tap(r.x + 100, r.y + 30)
    d.wait(0.5)
    d.check(top().name == "pbui_settings", "choosing closed it")
    local sub = found.sub_item_table_func and found.sub_item_table_func() or found.sub_item_table
    local function checked(i)
        local it = sub[i]
        return it.checked_func and it.checked_func() or it.checked
    end
    d.check(checked(other), "the other value is chosen")

    -- Put it back
    d.tap(400, row.rect.y + 50)
    d.wait(0.5)
    local r2 = top():itemRect(was or 1)
    d.tap(r2.x + 100, r2.y + 30)
    d.wait(0.5)
    d.check(checked(was or 1), "and back")
    UIManager:close(s)
end
