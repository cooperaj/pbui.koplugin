--[[--
PocketBook UI: makes KOReader's reading view look and work like PocketBook's own reader.

@module koplugin.pbui
--]]

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local PBUI = WidgetContainer:extend{
    name = "pbui",
    is_doc_only = true, -- only the reader, not the file manager
}

function PBUI:init()
    logger.info("pbui: loaded for", self.ui.document and self.ui.document.file)
end

return PBUI
