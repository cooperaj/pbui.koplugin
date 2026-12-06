-- pbui's settings in KOReader's menu (menuitems.lua): Tools > PocketBook UI, registered by
-- main.lua; Streamline interactions on by default, its help with it, a tap flipping it.
-- On the Settings screen the help shows under the name, the row taller for it.
return function(d)
    local UIManager = require("ui/uimanager")
    local ui = d.reader()
    G_reader_settings:delSetting("pbui_streamline")

    -- Its switch: pbui's item in KOReader's Tools tab, with its help
    local items = {}
    ui.pbui:addToMainMenu(items)
    local item = items.pbui and items.pbui.sub_item_table[1]
    d.check(
        items.pbui.sorting_hint == "tools" and item and item.checked_func() == true,
        "PocketBook UI > Streamline interactions, on"
    )
    d.check(
        type(item.pbui_help) == "string" and item.help_text == item.pbui_help,
        "its help, shown and on a hold"
    )
    -- A tap flips it, no dialog
    local depth = #UIManager._window_stack
    item.callback()
    d.check(
        item.checked_func() == false
            and G_reader_settings:isFalse("pbui_streamline")
            and #UIManager._window_stack == depth,
        "a tap: off, no dialog"
    )
    item.callback()
    d.check(item.checked_func() == true, "again: on")
    G_reader_settings:delSetting("pbui_streamline")

    -- On the Settings screen: taller than a plain row, the help under the name
    local SettingsScreen = require("pbui/reader/settingsscreen")
    local s = SettingsScreen:new { ui = ui }
    table.insert(
        s.pages,
        { title = "PocketBook UI", items = items.pbui.sub_item_table, offset = 0 }
    )
    s:show()
    d.wait(0.5)
    local row = s:rowRects()[1]
    d.check(row.item == item and row.rect.h > s.row_h, "the row's taller, for its help")
    d.tap(600, row.rect.y + row.rect.h - 20)
    d.wait(1)
    d.check(
        item.checked_func() == false
            and UIManager._window_stack[#UIManager._window_stack].widget == s,
        "a tap on its help: flipped, still on the screen"
    )
    s:close()
    G_reader_settings:delSetting("pbui_streamline")
    UIManager:setDirty(ui, "ui")

    -- Other settings join the list (MenuItems.add): shown where available says, replaced by id
    local MenuItems = require("pbui/reader/menuitems")
    local listed = #MenuItems.SETTINGS
    local before = {}
    MenuItems.addTo(before)
    local n = #before.pbui.sub_item_table
    local value = false
    MenuItems.add {
        id = "test",
        text = "Test",
        explanation = "x",
        get = function()
            return value
        end,
        set = function(on)
            value = on
        end,
        available = function()
            return false
        end,
    }
    local more = {}
    MenuItems.addTo(more)
    d.check(
        #MenuItems.SETTINGS == listed + 1 and #more.pbui.sub_item_table == n,
        "a setting not available: not shown"
    )
    MenuItems.add {
        id = "test",
        text = "Test",
        explanation = "x",
        get = function()
            return value
        end,
        set = function(on)
            value = on
        end,
    }
    more = {}
    MenuItems.addTo(more)
    d.check(
        #MenuItems.SETTINGS == listed + 1
            and #more.pbui.sub_item_table == n + 1
            and more.pbui.sub_item_table[n + 1].text == "Test",
        "added again by id: replaced, shown"
    )
    table.remove(MenuItems.SETTINGS)
end
