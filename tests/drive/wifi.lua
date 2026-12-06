-- KOReader's Wi-Fi through the firmware's network agent (wifi.lua), with stand-ins for the
-- agent: the panel's switch asked first, a known network joined, the firmware's dialog
-- only for the user's toggle, and the switch left alone by anything else.
return function(d)
    local NetAgent = require("pbui/device/netagent")
    local Wifi = require("pbui/device/wifi")
    local Options = require("pbui/base/options")
    local NetworkMgr = require("ui/network/manager")
    local saved_agent, saved_on, saved_off = {}, NetworkMgr.turnOnWifi, NetworkMgr.turnOffWifi
    local saved_is_on = NetworkMgr.isWifiOn
    for k, v in pairs(NetAgent) do
        saved_agent[k] = v
    end
    local saved_abort = NetworkMgr._abortWifiConnection
    local saved_setting = G_reader_settings:readSetting("pbui_silent_wifi")

    -- The backend's own, standing in for the firmware's dialog
    local own = { on = 0, off = 0 }
    NetworkMgr.turnOnWifi = function(_self, cb)
        own.on = own.on + 1
        if cb then cb() end
    end
    NetworkMgr.turnOffWifi = function(_self, cb)
        own.off = own.off + 1
        if cb then cb() end
    end

    local calls, switch, linked
    local function reset()
        calls = { connect = 0, switch_on = 0, disconnect = 0, abort = 0, done = 0 }
        switch, linked = true, false
        own.on, own.off = 0, 0
    end
    NetAgent.available = function()
        return true
    end
    local UIManager = require("ui/uimanager")
    NetAgent.checkSwitch = function(cb)
        UIManager:scheduleIn(switch == nil and 1 or 0.2, function()
            cb(switch)
        end)
    end
    NetAgent.connect = function(switch_on)
        calls.connect = calls.connect + 1
        if switch_on then calls.switch_on = calls.switch_on + 1 end
    end
    NetAgent.linked = function()
        return linked
    end
    NetAgent.disconnect = function()
        calls.disconnect = calls.disconnect + 1
    end
    NetworkMgr._abortWifiConnection = function(self)
        calls.abort = calls.abort + 1
        self:turnOffWifi() -- as on a device with a seamless toggle, the PocketBook
    end
    local function cb()
        calls.done = calls.done + 1
    end
    -- The backend's own reads the link
    NetworkMgr.isWifiOn = function()
        return linked
    end

    Wifi.connect_interactive, Wifi.connect_background, Wifi.disconnect_timeout = 2, 2, 1
    Wifi.install()

    -- Switch on, a known network: joined without the dialog
    reset()
    NetworkMgr:turnOnWifi(cb, true)
    d.wait(0.4)
    d.check(calls.connect == 1 and calls.switch_on == 0, "switch on: joins, the switch as it is")
    linked = true
    d.wait(1.2)
    d.check(calls.done == 1 and own.on == 0, "linked: KOReader's callback, no dialog")

    -- Switch off: the user's toggle turns it on; anything else doesn't connect
    reset()
    switch = false
    NetworkMgr:turnOnWifi(cb, true)
    d.wait(0.4)
    d.check(calls.connect == 1 and calls.switch_on == 1, "the user's toggle turns the switch on")
    reset()
    switch = false
    NetworkMgr:turnOnWifi(cb, false)
    d.wait(0.4)
    d.check(
        calls.connect == 0 and calls.abort == 1 and calls.disconnect == 0 and calls.done == 0,
        "a background attempt leaves the switch off and nothing to disconnect"
    )
    reset()
    switch = nil
    NetworkMgr:turnOnWifi(cb, false)
    d.wait(1.4)
    d.check(calls.connect == 0 and calls.abort == 1, "nor with no answer from the agent")

    -- No known network: the dialog for the user, quiet for anything else
    reset()
    NetworkMgr:turnOnWifi(cb, true)
    d.wait(2.8)
    d.check(own.on == 1 and calls.done == 1, "the user's toggle falls back to the dialog")
    reset()
    NetworkMgr:turnOnWifi(cb, false)
    d.wait(2.8)
    d.check(
        own.on == 0 and calls.abort == 1 and calls.disconnect == 1 and calls.done == 0,
        "a background attempt gives up and disconnects"
    )

    -- Off: the agent disconnects; mid-connect, that's the end of the attempt
    reset()
    NetworkMgr:turnOffWifi(cb)
    d.check(calls.disconnect == 1 and calls.done == 1 and own.off == 0, "off disconnects")
    reset()
    NetworkMgr:turnOnWifi(cb, true)
    d.wait(0.4)
    NetworkMgr:turnOffWifi()
    linked = true
    d.wait(1.2)
    d.check(calls.done == 0 and own.on == 0, "turned off mid-connect, nothing after")

    -- Off while the link drops, so the menu's tick doesn't flip back on
    reset()
    linked = true
    d.check(NetworkMgr:isWifiOn(), "on while linked")
    NetworkMgr:turnOffWifi()
    d.check(not NetworkMgr:isWifiOn(), "off from the tap, the link still up")
    linked = false
    d.check(not NetworkMgr:isWifiOn(), "off once the link's down")
    linked = true
    d.check(NetworkMgr:isWifiOn(), "and reading the link again after")
    NetworkMgr:turnOffWifi()
    d.wait(1.2)
    d.check(NetworkMgr:isWifiOn(), "a link that never drops reads on again after the timeout")
    NetworkMgr:turnOffWifi()
    NetworkMgr:turnOnWifi(cb, true)
    d.check(NetworkMgr:isWifiOn(), "turning on ends the wait")
    d.wait(0.4)

    -- Off in the settings: the backend's own
    reset()
    Options.setSilentWifi(false)
    NetworkMgr:turnOnWifi(cb, true)
    NetworkMgr:turnOffWifi()
    d.check(
        own.on == 1 and own.off == 1 and calls.connect == 0,
        "off in the settings, the backend's own"
    )

    for k, v in pairs(saved_agent) do
        NetAgent[k] = v
    end
    NetworkMgr.turnOnWifi, NetworkMgr.turnOffWifi = saved_on, saved_off
    NetworkMgr.isWifiOn = saved_is_on
    NetworkMgr._abortWifiConnection = saved_abort
    G_reader_settings:saveSetting("pbui_silent_wifi", saved_setting)
end
