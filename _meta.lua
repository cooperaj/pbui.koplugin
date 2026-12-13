-- Run without main.lua when the plugin is disabled, so it loads the catalog itself then
local _ = require("pbui/base/l10n")
if not _.loaded then _.load() end
return {
    fullname = _("PocketBook UI"),
    description = _([[Makes the reader look and work like PocketBook's own reader.]]),
}
