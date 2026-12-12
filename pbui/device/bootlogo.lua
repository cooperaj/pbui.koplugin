--[[--
The firmware's Boot Logo (Settings > Personalize > Logos) as the page being read. While it's
Current Page (`bootlogo` = `@snapshot` in global.cfg) the page is saved at each sleep, as the
firmware's own reader does, for "Keep the page on screen as your device starts"
(firstpaint.lua) to keep up. Turning that setting on offers to set the Boot Logo; turning it
off puts back what was there before.
Detail: SilverBullet Projects/pbui/Device integration (Wi-Fi, wake sync and boot page)
]]

local ffi = require("ffi")
local logger = require("logger")

local InkView = require("pbui/base/inkview")
local PbMessage = require("pbui/widgets/pbmessage")
local _ = require("pbui/base/l10n")

local BootLogo = {
    key = "bootlogo",
    snapshot = "@snapshot",
    default = "@default_boot_logo",
    -- Its value before pbui set it, to put back
    was_setting = "pbui_boot_logo_was",
}

-- The firmware's functions, or false. GetGlobalConfig, ReadString and PageSnapshot are
-- declared by KOReader (ffi/inkview_h); the settings app writes the Boot Logo with the rest.
local function firmware()
    -- Tests give a stand-in for the firmware's functions
    if BootLogo.stand_in then return BootLogo.stand_in end
    return InkView.load(
        "boot logo",
        [[
        void WriteString(iconfig *, const char *, const char *);
        int SaveConfig(iconfig *);
        void NotifyConfigChanged(void);
        void RestoreStartupLogo(void);
    ]],
        {
            "GetGlobalConfig",
            "ReadString",
            "PageSnapshot",
            "WriteString",
            "SaveConfig",
            "NotifyConfigChanged",
            "RestoreStartupLogo",
        }
    )
end

--- The Boot Logo's value, or nil off a PocketBook
function BootLogo.value()
    local iv = firmware()
    if not iv then return nil end
    local value = iv.ReadString(iv.GetGlobalConfig(), BootLogo.key, BootLogo.default)
    return value ~= nil and ffi.string(value) or BootLogo.default
end

-- Saved to global.cfg, and the firmware told, as its settings app does
local function write(iv, value)
    local cfg = iv.GetGlobalConfig()
    iv.WriteString(cfg, BootLogo.key, value)
    iv.SaveConfig(cfg)
    iv.NotifyConfigChanged()
end

--- At each sleep, while the Boot Logo is Current Page: the page on screen saved as it.
--- Left to pocketbooksync where that's loaded: it does the same at its Suspend.
function BootLogo.onSuspend(ui)
    if ui and ui.pocketbooksync then return end
    if BootLogo.value() ~= BootLogo.snapshot then return end
    local ok, err = pcall(firmware().PageSnapshot)
    if not ok then logger.warn("pbui: boot logo: PageSnapshot failed:", err) end
end

--- "Keep the page on screen" turned on: with the Boot Logo not Current Page, asks to set it,
--- keeping what it was to put back
-- A sentence's parts, with the names given in bold where the translation puts %1, %2:
-- one string to translate, whatever order a language puts them in
local function boldParts(template, ...)
    local names, parts, pos = { ... }, {}, 1
    for from, n, to in template:gmatch("()%%(%d)()") do
        if from > pos then table.insert(parts, { text = template:sub(pos, from - 1) }) end
        table.insert(parts, { text = names[tonumber(n)] or "", bold = true })
        pos = to
    end
    if pos <= #template then table.insert(parts, { text = template:sub(pos) }) end
    return parts
end

function BootLogo.offer()
    local current = BootLogo.value()
    if not current or current == BootLogo.snapshot then return end
    PbMessage.question {
        -- The firmware's own names for the setting and its choice, bold as they're named
        parts = boldParts(
            -- @translators %1 is the firmware's Boot Logo setting and %2 its Current
            -- Page choice, both shown in bold
            _("Set your device's %1 to %2, so your page shows as your device starts?"),
            _("Boot Logo"),
            _("Current Page")
        ),
        on_yes = function()
            G_reader_settings:saveSetting(BootLogo.was_setting, current)
            write(firmware(), BootLogo.snapshot)
            logger.info("pbui: boot logo: set to current page, was", current)
        end,
    }
end

--- Turned off: the Boot Logo put back as it was, if pbui set it and it's still Current Page
--- (one changed since in the firmware's settings is left as it is)
function BootLogo.restore()
    local was = G_reader_settings:readSetting(BootLogo.was_setting)
    if not was then return end
    G_reader_settings:delSetting(BootLogo.was_setting)
    local iv = firmware()
    if not iv or BootLogo.value() ~= BootLogo.snapshot then return end
    write(iv, was)
    -- The firmware's logo for that setting, in place of the last page saved
    iv.RestoreStartupLogo()
    logger.info("pbui: boot logo: put back to", was)
end

return BootLogo
