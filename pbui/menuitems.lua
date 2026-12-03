--[[--
pbui's own settings in KOReader's menu: Tools > PocketBook UI (and so the Settings screen,
settings.lua). Each setting is data, `{ text, explanation, get, set }`, made a row whose
switch shows it (checked_func) and whose tap opens the firmware's dialog
(commondialog.lua): its name as the title, what it does, DISABLE | ENABLE; the row redrawn
after a choice, × leaving it as it was. main.lua only registers it (MenuItems.addTo).
]]

local _ = require("gettext")

local CommonDialog = require("pbui/commondialog")
local Options = require("pbui/options")

local MenuItems = {}

--- The settings, in the order the menu lists them
MenuItems.SETTINGS = {
    {
        text = _("Streamline interactions"),
        explanation = _("Reduces the prompts and information messages that follow your actions. Keeps the ones that protect your data."),
        get = Options.streamline,
        set = Options.setStreamline,
    },
}

--- A setting's row in KOReader's menu
function MenuItems.row(setting)
    return {
        text = setting.text,
        checked_func = setting.get,
        keep_menu_open = true,
        callback = function(touchmenu)
            CommonDialog:new{
                title = setting.text,
                text = setting.explanation,
                buttons = { _("Disable"), _("Enable") },
                on_choose = function(i)
                    setting.set(i == 2)
                    if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
                end,
            }:show()
        end,
    }
end

--- pbui's item, for a plugin's addToMainMenu: in the Tools tab, its settings' rows under it
function MenuItems.addTo(menu_items)
    local rows = {}
    for _i, setting in ipairs(MenuItems.SETTINGS) do table.insert(rows, MenuItems.row(setting)) end
    menu_items.pbui = {
        text = _("PocketBook UI"),
        sorting_hint = "tools",
        sub_item_table = rows,
    }
end

return MenuItems
