--[[--
Keep the page on screen as KOReader starts, on a PocketBook.

With KOReader's Cover image plugin saving the page being read as the device's power-off
and boot picture, the page is back on screen moments after the power button, while the
system and KOReader start behind it. KOReader would take it away: opening the last book,
it paints "Opening file…" (ReaderUI:showReaderCoroutine's forceRePaint) and, the first
refresh after a boot clearing the whole screen on a PocketBook, leaves a blank screen
until the book's laid out. Skipping that one repaint leaves the page up until the book
shows it again.

That repaint happens before the reader loads its plugins, so the skip is set up by a
userpatch, which KOReader runs earlier: a few lines (the stub below) that load this file
from the plugin's folder and call apply(). The plugin writes the stub while the setting's
on and removes it when it's turned off. Disabled in KOReader's patch management (renamed
.disabled), it's left alone.

Only on KOReader's first start after a boot, as in Lomig's 2-skip-first-repaint.lua, whose
flag file it shares so that only one of the two ever skips. Later starts don't clear the
screen, so the message can show.

At apply() time only KOReader's own modules can be required: the plugin's folder isn't on
package.path.
]]

local DataStorage = require("datastorage")
local Device = require("device")
local UIManager = require("ui/uimanager")
local _ = require("gettext")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local FirstPaint = {
    setting = "pbui_keep_boot_page",
    stub_name = "2-pbui-keep-boot-page.lua",
    -- Gone at a boot (tmpfs), so present means KOReader has started since
    started_flag = "/tmp/koreader_do_not_skip_first_repaint",
}

--- Whether this device has it (tests replace it)
function FirstPaint.available()
    return Device:isPocketBook()
end

function FirstPaint.enabled()
    return G_reader_settings:nilOrTrue(FirstPaint.setting)
end

local function pluginDisabled()
    local disabled = G_reader_settings:readSetting("plugins_disabled")
    return type(disabled) == "table" and disabled.pbui
end

local function stubPath()
    return DataStorage:getPatchesDir() .. "/" .. FirstPaint.stub_name
end

local function stubSource(plugin_path)
    return string.format(
        [[
-- Written by the PocketBook UI plugin (pbui.koplugin) for its setting "Keep the page on
-- screen as KOReader starts" (Tools > PocketBook UI). Turning that off removes this file.
local path = %q
if require("libs/libkoreader-lfs").attributes(path, "mode") == "file" then
    dofile(path).apply()
end
]],
        plugin_path .. "/pbui/device/firstpaint.lua"
    )
end

local function readFile(path)
    local f = io.open(path, "r")
    if not f then return end
    local s = f:read("*a")
    f:close()
    return s
end

--- Writes or removes the stub to match the setting. plugin_path: the plugin's folder.
function FirstPaint.sync(plugin_path)
    local path = stubPath()
    if not (FirstPaint.available() and FirstPaint.enabled()) then
        if lfs.attributes(path, "mode") == "file" then
            os.remove(path)
            logger.info("pbui: keep boot page: removed", path)
        end
        return
    end
    if lfs.attributes(path .. ".disabled", "mode") then return end -- patch management's
    local source = stubSource(plugin_path)
    if readFile(path) == source then return end
    local dir = DataStorage:getPatchesDir()
    if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
    local f = io.open(path, "w")
    if not f then
        logger.warn("pbui: keep boot page: can't write", path)
        return
    end
    f:write(source)
    f:close()
    logger.info("pbui: keep boot page: wrote", path)
end

function FirstPaint.setEnabled(on, plugin_path)
    G_reader_settings:saveSetting(FirstPaint.setting, on)
    FirstPaint.sync(plugin_path)
end

--- From the stub, at startup: skips UIManager's first forceRePaint, on the first start
--- after a boot. Returns whether it did set that up.
function FirstPaint.apply()
    if not FirstPaint.enabled() or pluginDisabled() or not FirstPaint.available() then
        return false
    end
    if lfs.attributes(FirstPaint.started_flag, "mode") == "file" then
        logger.dbg("pbui: keep boot page: not the first start since the boot")
        return false
    end
    local f = io.open(FirstPaint.started_flag, "w")
    if f then
        f:write("1")
        f:close()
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
--- plugin_path: the plugin's folder, for the stub
function FirstPaint.setting(plugin_path)
    return {
        id = "keep_boot_page",
        text = _("Keep the page on screen as KOReader starts"),
        explanation = _(
            "Shows the page you were reading while KOReader starts. Needs Cover image to save the current page as the power-off screen." -- luacheck: ignore 631
        ),
        get = FirstPaint.enabled,
        set = function(on)
            FirstPaint.setEnabled(on, plugin_path)
        end,
        available = FirstPaint.available,
    }
end

return FirstPaint
