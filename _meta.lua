-- KOReader runs this after main.lua, which has loaded pbui's catalog, with the plugin's
-- folder on package.path; for a disabled plugin it runs this file alone
local _ = require("pbui/base/l10n")
if not _.loaded then _.load() end
return {
    fullname = _("PocketBook UI"),
    description = _([[Makes the reader look and work like PocketBook's own reader.]]),
}
