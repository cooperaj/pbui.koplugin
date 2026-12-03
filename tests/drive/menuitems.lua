-- pbui's settings in KOReader's menu (menuitems.lua): Tools > PocketBook UI, registered by
-- main.lua; Streamline interactions on by default, a tap opening the firmware's dialog
-- (DISABLE | ENABLE, × leaving it), the row redrawn after a choice.
return function(d)
    local UIManager = require("ui/uimanager")
    local ui = d.reader()
    local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
    G_reader_settings:delSetting("pbui_streamline")

    -- Its switch: pbui's item in KOReader's Tools tab, with its help
    local items = {}
    ui.pbui:addToMainMenu(items)
    local item = items.pbui and items.pbui.sub_item_table[1]
    d.check(items.pbui.sorting_hint == "tools" and item and item.checked_func() == true,
        "PocketBook UI > Streamline interactions, on")
    -- A tap: the firmware's dialog, what it does, DISABLE | ENABLE; the row redrawn
    local redrawn = 0
    local touchmenu = { updateItems = function() redrawn = redrawn + 1 end }
    local function choose(i)
        item.callback(touchmenu)
        d.wait(1)
        local dlg = top()
        d.check(dlg.name == "pbui_common_dialog" and dlg.title == item.text
            and dlg.buttons[1] == "Disable" and dlg.buttons[2] == "Enable", "a tap: its dialog, DISABLE | ENABLE")
        if i then
            d.button(dlg, i)
        else
            dlg:onClose()
            d.wait(1)
        end
        d.check(top() ~= dlg, "closed")
    end
    choose(1)
    d.check(item.checked_func() == false and G_reader_settings:isFalse("pbui_streamline") and redrawn == 1, "DISABLE: off, the row redrawn")
    choose(nil)
    d.check(item.checked_func() == false, "× leaves it")
    choose(2)
    d.check(item.checked_func() == true and redrawn == 2, "ENABLE: on")
    G_reader_settings:delSetting("pbui_streamline")
    UIManager:setDirty(ui, "ui")
end
