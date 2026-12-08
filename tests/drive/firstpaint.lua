-- Keeping the page on screen as KOReader starts (firstpaint.lua): the userpatch stub
return function(d)
    local FirstPaint = require("pbui/device/firstpaint")
    local UIManager = require("ui/uimanager")
    local DataStorage = require("datastorage")
    local lfs = require("libs/libkoreader-lfs")
    local ui = d.reader()
    local plugin_path = ui.pbui.path

    local stub = DataStorage:getPatchesDir() .. "/" .. FirstPaint.stub_name
    local function exists(p)
        return lfs.attributes(p, "mode") == "file"
    end
    local available, flag = FirstPaint.available, FirstPaint.started_flag
    FirstPaint.started_flag = DataStorage:getDataDir() .. "/pbui-test-started"
    os.remove(FirstPaint.started_flag)
    local saved = G_reader_settings:readSetting(FirstPaint.setting)

    -- Off a PocketBook: no stub
    FirstPaint.available = function()
        return false
    end
    FirstPaint.sync(plugin_path)
    d.check(not exists(stub), "no stub off a PocketBook")
    FirstPaint.available = function()
        return true
    end

    -- On by default: the stub's written, pointing at the plugin's own file
    G_reader_settings:delSetting(FirstPaint.setting)
    FirstPaint.sync(plugin_path)
    d.check(exists(stub), "stub written while on")
    local f = io.open(stub)
    local src = f:read("*a")
    f:close()
    d.check(
        src:find(plugin_path .. "/pbui/device/firstpaint.lua", 1, true),
        "stub loads the plugin's file"
    )

    -- The stub at startup: the first forceRePaint skipped, the next one through
    local calls = 0
    local real = UIManager.forceRePaint
    UIManager.forceRePaint = function()
        calls = calls + 1
    end
    local counter = UIManager.forceRePaint
    -- The stub's dofile of the plugin's file gets this copy, with the test's stand-ins
    local real_dofile = dofile
    -- The test stands in for dofile
    -- selene: allow(incorrect_standard_library_use)
    dofile = function(p) -- luacheck: ignore
        if p == plugin_path .. "/pbui/device/firstpaint.lua" then return FirstPaint end
        return real_dofile(p)
    end
    dofile(stub)
    UIManager:forceRePaint()
    d.check(calls == 0, "first repaint skipped")
    d.check(UIManager.forceRePaint == counter, "forceRePaint restored after")
    UIManager:forceRePaint()
    d.check(calls == 1, "next repaint goes through")
    d.check(exists(FirstPaint.started_flag), "started flag set")

    -- A second start since the boot: nothing skipped
    dofile(stub)
    UIManager:forceRePaint()
    d.check(calls == 2, "not on a later start")
    os.remove(FirstPaint.started_flag)

    -- The plugin disabled in Plugin management: nothing skipped
    local disabled = G_reader_settings:readSetting("plugins_disabled")
    G_reader_settings:saveSetting("plugins_disabled", { pbui = true })
    d.check(FirstPaint.apply() == false, "not with the plugin disabled")
    G_reader_settings:saveSetting("plugins_disabled", disabled)
    UIManager.forceRePaint = real
    dofile = real_dofile -- luacheck: ignore

    -- Turned off: the stub goes, and isn't written again
    FirstPaint.setEnabled(false, plugin_path)
    d.check(not exists(stub), "stub removed when turned off")
    FirstPaint.sync(plugin_path)
    d.check(not exists(stub), "stays removed")
    d.check(FirstPaint.apply() == false, "apply does nothing when off")

    -- Disabled in patch management: left alone
    FirstPaint.setEnabled(true, plugin_path)
    os.rename(stub, stub .. ".disabled")
    FirstPaint.sync(plugin_path)
    d.check(not exists(stub), "not written again over patch management's disable")
    os.remove(stub .. ".disabled")

    G_reader_settings:saveSetting(FirstPaint.setting, saved)
    os.remove(FirstPaint.started_flag)
    FirstPaint.available, FirstPaint.started_flag = available, flag
end
