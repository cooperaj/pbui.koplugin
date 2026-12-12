--[[--
Keeps the boot logo's page on screen as KOReader starts, on a PocketBook, by skipping the first
"Opening file..." repaint after a boot (set up by a userpatch stub). The page itself is the
firmware's Boot Logo set to Current Page, saved at each sleep by bootlogo.lua (or by the
pocketbooksync plugin, where that's loaded). Same idea, and the same /tmp flag, as
pocketbooksync's own 2-skip-first-repaint.lua patch, so only one of the two applies.
Detail: SilverBullet Projects/pbui/Device integration (Wi-Fi, wake sync and boot page)
]]

local DataStorage = require("datastorage")
local Device = require("device")
local UIManager = require("ui/uimanager")
-- pbui's translations, but not when the boot stub runs this file (apply()): the plugin's
-- folder isn't on package.path then, and apply() shows no text
local has_l10n, _ = pcall(require, "pbui/base/l10n")
if not has_l10n then _ = require("gettext") end
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local FirstPaint = {
    setting_key = "pbui_keep_boot_page",
    stub_name = "2-pbui-keep-boot-page.lua",
    -- Gone at a boot (tmpfs), so present means KOReader has started since
    started_flag = "/tmp/koreader_do_not_skip_first_repaint",
}

--- Whether this device has it (tests replace it)
function FirstPaint.available()
    return Device:isPocketBook()
end

function FirstPaint.enabled()
    return G_reader_settings:nilOrTrue(FirstPaint.setting_key)
end

local function stubSource(plugin_path)
    return string.format(
        [[
-- Written by the PocketBook UI plugin (pbui.koplugin) for its setting "Keep the page on
-- screen as your device starts" (Tools > PocketBook UI). Turning that off removes this file.
local path = %q
if require("libs/libkoreader-lfs").attributes(path, "mode") == "file" then
    dofile(path).apply()
end
]],
        plugin_path .. "/pbui/device/firstpaint.lua"
    )
end

--- Writes or removes the stub to match the setting. plugin_path: the plugin's folder.
function FirstPaint.sync(plugin_path)
    local dir = DataStorage:getPatchesDir()
    local path = dir .. "/" .. FirstPaint.stub_name
    if not (FirstPaint.available() and FirstPaint.enabled()) then
        if lfs.attributes(path, "mode") == "file" then
            os.remove(path)
            logger.info("pbui: keep boot page: removed", path)
        end
        return
    end
    if lfs.attributes(path .. ".disabled", "mode") then return end -- patch management's
    local source = stubSource(plugin_path)
    local old = io.open(path, "r")
    if old then
        local current = old:read("*a")
        old:close()
        if current == source then return end
    end
    if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
    local file = io.open(path, "w")
    if not file then
        logger.warn("pbui: keep boot page: can't write", path)
        return
    end
    file:write(source)
    file:close()
    logger.info("pbui: keep boot page: wrote", path)
end

function FirstPaint.setEnabled(on, plugin_path)
    G_reader_settings:saveSetting(FirstPaint.setting_key, on)
    FirstPaint.sync(plugin_path)
end

--- From the stub, at startup: skips UIManager's first forceRePaint, on the first start
--- after a boot. Returns whether it did set that up. Only KOReader's own modules can be
--- required here: the plugin's folder isn't on package.path yet.
function FirstPaint.apply()
    local disabled = G_reader_settings:readSetting("plugins_disabled")
    local plugin_disabled = type(disabled) == "table" and disabled.pbui
    if not FirstPaint.enabled() or plugin_disabled or not FirstPaint.available() then
        return false
    end
    if lfs.attributes(FirstPaint.started_flag, "mode") == "file" then
        logger.dbg("pbui: keep boot page: not the first start since the boot")
        return false
    end
    local file = io.open(FirstPaint.started_flag, "w")
    if file then
        file:write("1")
        file:close()
    end

    local orig = UIManager.forceRePaint
    local skipped = false
    local function skipFirst(...)
        if skipped then return orig(...) end
        skipped = true
        -- Out of the way again, unless something has wrapped it since
        if UIManager.forceRePaint == skipFirst then UIManager.forceRePaint = orig end
        logger.dbg("pbui: keep boot page: skipped the first repaint")
    end
    UIManager.forceRePaint = skipFirst
    return true
end

--- The setting, for pbui's settings list (menuitems.lua: Tools > PocketBook UI);
--- plugin_path: the plugin's folder, for the stub; boot_logo: bootlogo.lua, passed in as
--- apply() can't require the plugin's modules
function FirstPaint.setting(plugin_path, boot_logo)
    return {
        id = "keep_boot_page",
        text = _("Keep the page on screen as your device starts"),
        explanation = _(
            "Start reading as soon as you turn your device on, while KOReader starts in the background." -- luacheck: ignore 631
        ),
        get = FirstPaint.enabled,
        set = function(on)
            FirstPaint.setEnabled(on, plugin_path)
            if on then
                boot_logo.offer()
            else
                boot_logo.restore()
            end
        end,
        available = FirstPaint.available,
    }
end

return FirstPaint
