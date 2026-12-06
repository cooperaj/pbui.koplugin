--[[--
pbui's own settings in KOReader's menu: Tools > PocketBook UI (and so the Settings screen,
settings.lua). Each setting is data, `{ id, text, explanation, get, set, available }`
(available: shown only where it says so, e.g. on a PocketBook), made a row whose
switch shows it (checked_func) and flips at a tap. Its explanation is a sentence or two
a reader takes in at a glance: the Settings screen shows it under the name (pbui_help);
KOReader's own menu, on a hold (help_text). main.lua only registers it
(MenuItems.addTo). Settings of features outside this list join it with MenuItems.add,
so every setting of the plugin's lives here.
]]

local _ = require("gettext")

local Options = require("pbui/base/options")

local MenuItems = {}

--- The settings, in the order the menu lists them
MenuItems.SETTINGS = {
    {
        id = "streamline",
        text = _("Streamline interactions"),
        explanation = _(
            "Reduces the prompts and information messages that follow your actions. Keeps the ones that protect your data." -- luacheck: ignore 631
        ),
        get = Options.streamline,
        set = Options.setStreamline,
    },
}

--- A setting added to the list (in its place if one with its id is there)
function MenuItems.add(setting)
    for i, s in ipairs(MenuItems.SETTINGS) do
        if s.id == setting.id then
            MenuItems.SETTINGS[i] = setting
            return
        end
    end
    table.insert(MenuItems.SETTINGS, setting)
end

--- A setting's row in KOReader's menu
function MenuItems.row(setting)
    return {
        text = setting.text,
        pbui_help = setting.explanation,
        help_text = setting.explanation,
        checked_func = setting.get,
        keep_menu_open = true,
        callback = function()
            setting.set(not setting.get())
        end,
    }
end

--- pbui's item, for a plugin's addToMainMenu: in the Tools tab, its settings' rows under it
function MenuItems.addTo(menu_items)
    local rows = {}
    for _i, setting in ipairs(MenuItems.SETTINGS) do
        if not setting.available or setting.available() then
            table.insert(rows, MenuItems.row(setting))
        end
    end
    menu_items.pbui = {
        text = _("PocketBook UI"),
        sorting_hint = "tools",
        sub_item_table = rows,
    }
end

return MenuItems
