-- The wake sync (wakesync.lua), with stand-ins for the firmware's network and KOReader's
-- connectivity check: a connection made on a wake and dropped once things are quiet, and
-- the wakes it leaves alone.
return function(d)
    local WakeSync = require("pbui/device/wakesync")
    local Options = require("pbui/base/options")
    local Sync = require("pbui/device/sync")
    local UIManager = require("ui/uimanager")
    local ui = d.reader()

    WakeSync.connect_timeout, WakeSync.min_session, WakeSync.settle, WakeSync.max_session =
        3, 1, 0.2, 4
    local auto_syncs = Sync.autoSyncs
    Sync.autoSyncs = function()
        return true
    end
    local saved_setting = G_reader_settings:readSetting("pbui_wake_sync")

    local calls, linked, in_use, busy, switch
    local function reset()
        calls = { connect = 0, announce = 0, turnOff = 0, giveUp = 0 }
        linked, in_use, busy, switch = false, false, false, true
    end
    WakeSync.stand_in = {
        available = function()
            return true
        end,
        inUse = function()
            return in_use
        end,
        checkSwitch = function(cb)
            UIManager:scheduleIn(switch == nil and 1 or 0.2, function()
                cb(switch)
            end)
        end,
        connect = function()
            calls.connect = calls.connect + 1
        end,
        linked = function()
            return linked
        end,
        announce = function(cb)
            calls.announce = calls.announce + 1
            cb()
        end,
        giveUp = function()
            calls.giveUp = calls.giveUp + 1
        end,
        turnOff = function()
            calls.turnOff = calls.turnOff + 1
        end,
        busy = function()
            return busy
        end,
    }

    -- A wake: connects, and once connected and quiet, turns Wi-Fi off
    reset()
    WakeSync.onResume(ui, false)
    d.check(calls.connect == 0 and WakeSync.active(), "a wake asks for the panel's switch first")
    d.wait(0.3)
    d.check(calls.connect == 1 and WakeSync.active(), "and connects with it on")
    d.wait(1.2)
    d.check(calls.announce == 0, "not announced before the link's up")
    linked = true
    d.wait(1.2)
    d.check(calls.announce == 1 and calls.turnOff == 0, "announced once linked, still on")
    d.wait(1.5)
    d.check(calls.turnOff == 1 and not WakeSync.active(), "off once quiet")

    -- BookOrbit's queue still going: stays on until it's done
    reset()
    linked, busy = true, true
    WakeSync.onResume(ui, false)
    d.wait(2.8)
    d.check(calls.turnOff == 0 and WakeSync.active(), "on while the queue's busy")
    busy = false
    d.wait(0.6)
    d.check(calls.turnOff == 1 and not WakeSync.active(), "off once the queue's done")

    -- Wakes it leaves alone
    reset()
    WakeSync.onResume(ui, true)
    d.check(calls.connect == 0, "not the system panel's wake")
    in_use = true
    WakeSync.onResume(ui, false)
    d.check(calls.connect == 0, "not with Wi-Fi already in use")
    in_use = false
    Options.setWakeSync(false)
    WakeSync.onResume(ui, false)
    d.check(calls.connect == 0, "not when turned off in the settings")
    Options.setWakeSync(true)
    Sync.autoSyncs = function()
        return false
    end
    WakeSync.onResume(ui, false)
    d.check(calls.connect == 0, "not without a plugin syncing by itself")
    Sync.autoSyncs = function()
        return true
    end

    -- The panel's Wi-Fi switch off, or no answer: left alone, never connected
    reset()
    switch = false
    WakeSync.onResume(ui, false)
    d.wait(0.3)
    d.check(calls.connect == 0 and not WakeSync.active(), "not with the panel's Wi-Fi off")
    reset()
    switch = nil
    WakeSync.onResume(ui, false)
    d.wait(1.3)
    d.check(calls.connect == 0 and not WakeSync.active(), "not without the agent's answer")
    reset()
    switch = nil
    WakeSync.onResume(ui, false)
    WakeSync.onSuspend()
    d.check(calls.giveUp == 0 and not WakeSync.active(), "a sleep before connecting does nothing")

    -- No known network: gives up quietly
    reset()
    WakeSync.onResume(ui, false)
    d.wait(3.8)
    d.check(
        calls.giveUp == 1 and calls.announce == 0 and not WakeSync.active(),
        "gives up without a network"
    )

    -- Asleep again before it's done: Wi-Fi off at once
    reset()
    WakeSync.onResume(ui, false)
    d.wait(0.3)
    WakeSync.onSuspend()
    d.check(calls.giveUp == 1 and not WakeSync.active(), "a sleep mid-connect gives up")
    reset()
    linked, busy = true, true
    WakeSync.onResume(ui, false)
    d.wait(1.5)
    WakeSync.onSuspend()
    d.check(calls.turnOff == 1 and not WakeSync.active(), "a sleep once connected turns it off")
    d.wait(1)
    d.check(calls.turnOff == 1, "and nothing after")

    -- A book opening: a session as a wake; the book closing (KOReader quitting or
    -- restarting closes it too) ends it, Wi-Fi off
    reset()
    linked = true
    WakeSync.onBookOpen(ui)
    d.wait(1.5)
    d.check(
        calls.connect == 1 and calls.announce == 1 and WakeSync.active(),
        "a book opening connects"
    )
    WakeSync.onCloseDocument()
    d.check(calls.turnOff == 1 and not WakeSync.active(), "the book closing turns it off")
    reset()
    WakeSync.onBookOpen(ui)
    d.wait(0.3)
    WakeSync.onCloseDocument()
    d.check(calls.giveUp == 1 and not WakeSync.active(), "closing mid-connect gives up")
    reset()
    switch = nil
    WakeSync.onBookOpen(ui)
    WakeSync.onCloseDocument()
    d.check(
        calls.giveUp == 0 and calls.turnOff == 0 and not WakeSync.active(),
        "closing before connecting, nothing to turn off"
    )
    reset()
    Options.setWakeSync(false)
    WakeSync.onBookOpen(ui)
    d.wait(0.3)
    d.check(calls.connect == 0, "a book opening, not when turned off in the settings")
    Options.setWakeSync(true)

    -- Through the plugin: a Resume event starts it, a Suspend ends it
    reset()
    UIManager:broadcastEvent(require("ui/event"):new("Resume"))
    d.wait(0.3)
    d.check(calls.connect == 1, "a Resume event wakes it")
    UIManager:broadcastEvent(require("ui/event"):new("Suspend"))
    d.check(not WakeSync.active(), "a Suspend event ends it")

    WakeSync.stand_in = nil
    Sync.autoSyncs = auto_syncs
    G_reader_settings:saveSetting("pbui_wake_sync", saved_setting)

    -- The branch's settings live with pbui's own (Tools > PocketBook UI, menuitems.lua), on
    -- a PocketBook only: none of them under Network or Screen any more
    local MenuItems = require("pbui/reader/menuitems")
    local saved = {}
    for _index, setting in ipairs(MenuItems.SETTINGS) do
        saved[setting] = setting.available
        if setting.available then
            setting.available = function()
                return true
            end
        end
    end
    local items = {}
    d.reader().pbui:addToMainMenu(items)
    for setting, f in pairs(saved) do
        setting.available = f
    end
    local texts = {}
    for _index, row in ipairs(items.pbui.sub_item_table) do
        table.insert(texts, row.text)
    end
    d.check(
        #texts == 4
            and texts[1] == require("gettext")("Streamline interactions")
            and items.pbui_wake_sync == nil
            and items.pbui_silent_wifi == nil
            and items.pbui_keep_boot_page == nil,
        "the settings under PocketBook UI: " .. table.concat(texts, " | ")
    )
    local hidden = {}
    d.reader().pbui:addToMainMenu(hidden)
    d.check(#hidden.pbui.sub_item_table == 1, "off a PocketBook: Streamline interactions alone")
end
