-- The firmware's Boot logo as the page being read (bootlogo.lua), with a stand-in firmware:
-- the page saved at sleep, and the Boot logo set and put back with the setting
return function(d)
    local UIManager = require("ui/uimanager")
    local BootLogo = require("pbui/device/bootlogo")
    local FirstPaint = require("pbui/device/firstpaint")
    local ui = d.reader()
    local plugin_path = ui.pbui.path

    d.wait(0.5)
    G_reader_settings:saveSetting("pbui_streamline", false)
    local saved_on = G_reader_settings:readSetting(FirstPaint.setting_key)
    G_reader_settings:delSetting(BootLogo.was_setting)

    local cfg = { bootlogo = "/mnt/ext1/system/logo/bootlogo/mine.bmp" }
    local snapshots, restores, notified = 0, 0, 0
    BootLogo.stand_in = {
        GetGlobalConfig = function()
            return cfg
        end,
        ReadString = function(c, key, default)
            return c[key] or default
        end,
        WriteString = function(c, key, value)
            c[key] = value
        end,
        SaveConfig = function()
            return 0
        end,
        NotifyConfigChanged = function()
            notified = notified + 1
        end,
        PageSnapshot = function()
            snapshots = snapshots + 1
            return 0
        end,
        RestoreStartupLogo = function()
            restores = restores + 1
        end,
    }
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local setting = FirstPaint.setting(plugin_path, BootLogo)

    -- Not Current page: no snapshot at sleep
    BootLogo.onSuspend(ui)
    d.check(snapshots == 0, "no snapshot while the Boot logo is a picture")

    -- Turned on: asked; NO leaves it
    setting.set(true)
    d.wait(1)
    local q = top()
    d.check(q.name == "pbui_question", "asked to set the Boot logo")
    d.shot("bootlogo-question")
    d.button(q, 1)
    d.check(cfg.bootlogo:match("mine%.bmp$") and notified == 0, "NO: left as it was")
    d.check(G_reader_settings:hasNot(BootLogo.was_setting), "NO: nothing kept to put back")

    -- Turned on again: YES sets Current page and keeps the old value
    setting.set(false)
    setting.set(true)
    d.wait(1)
    d.button(top(), 2)
    d.check(
        cfg.bootlogo == "@snapshot" and notified == 1,
        "YES: set to Current page, firmware told"
    )
    d.check(
        G_reader_settings:readSetting(BootLogo.was_setting)
            == "/mnt/ext1/system/logo/bootlogo/mine.bmp",
        "the old value kept"
    )

    -- Already Current page: not asked again
    setting.set(true)
    d.wait(0.5)
    d.check(top().name ~= "pbui_question", "not asked when already Current page")

    -- Current page: the page saved at sleep, unless pocketbooksync is there to do it
    BootLogo.onSuspend(ui)
    d.check(snapshots == 1, "snapshot at sleep")
    BootLogo.onSuspend { pocketbooksync = {} }
    d.check(snapshots == 1, "left to pocketbooksync where it's loaded")

    -- Turned off: put back, with the firmware's logo restored
    setting.set(false)
    d.check(cfg.bootlogo == "/mnt/ext1/system/logo/bootlogo/mine.bmp", "turned off: put back")
    d.check(restores == 1 and notified == 2, "the firmware told and its logo restored")
    d.check(G_reader_settings:hasNot(BootLogo.was_setting), "nothing left to put back")

    -- Set by pbui, then changed in the firmware's settings: left as the user made it
    setting.set(true)
    d.wait(1)
    d.button(top(), 2)
    cfg.bootlogo = "@default_boot_logo"
    setting.set(false)
    d.check(cfg.bootlogo == "@default_boot_logo" and restores == 1, "a later choice left alone")
    d.check(G_reader_settings:hasNot(BootLogo.was_setting), "and forgotten")

    BootLogo.stand_in = nil
    G_reader_settings:saveSetting(FirstPaint.setting_key, saved_on)
    FirstPaint.sync(plugin_path)
end
