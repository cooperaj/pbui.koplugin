--[[--
Sync on wake, on a PocketBook: a Wi-Fi connection made when the device wakes or a book opens,
for the sync plugins' own automatic sync, and dropped again after.
Detail: SilverBullet Projects/pbui/Device integration (Wi-Fi, wake sync and boot page)
]]

local Event = require("ui/event")
local NetAgent = require("pbui/device/netagent")
local NetworkMgr = require("ui/network/manager")
local Options = require("pbui/base/options")
local Sync = require("pbui/device/sync")
local UIManager = require("ui/uimanager")
local _ = require("pbui/base/l10n")
local logger = require("logger")
local time = require("ui/time")

local WakeSync = {
    -- Seconds; tests shorten them
    connect_timeout = 20, -- for the connection, from the wake
    min_session = 8, -- after connecting, for the syncs that give no sign they're done
    settle = 2, -- between checks that everything's done
    max_session = 90, -- after connecting, whatever's still going
}

-- The firmware and KOReader's network, as this uses them; tests replace any of these
-- through WakeSync.stand_in.
local function real()
    return {
        available = NetAgent.available,
        checkSwitch = NetAgent.checkSwitch,
        -- Someone else's connection, or one on its way
        inUse = function()
            return NetworkMgr.pending_connection or NetworkMgr:isConnected()
        end,
        connect = function()
            NetworkMgr.pending_connection = true
            NetAgent.connect(false)
        end,
        linked = NetAgent.linked,
        -- KOReader's check, which broadcasts NetworkConnected and clears pending_connection
        announce = function(callback)
            NetworkMgr:scheduleConnectivityCheck(callback)
        end,
        giveUp = function()
            NetworkMgr:unscheduleConnectivityCheck()
            NetworkMgr.pending_connection = false
            NetAgent.disconnect()
        end,
        -- Less KOReader's NetworkDisconnecting: that has plugins push one more sync over a
        -- connection about to go
        turnOff = function()
            NetAgent.disconnect()
            UIManager:broadcastEvent(Event:new("NetworkDisconnected"))
        end,
        -- BookOrbit's queue of sync jobs, the only one that tells
        busy = function(ui)
            local bo = ui.bookorbit
            local coord = bo and bo.getSyncCoordinator and bo:getSyncCoordinator()
            if not coord then return false end
            return (coord.isBusy and coord:isBusy()) or (coord.pending_count or 0) > 0
        end,
    }
end

local function net()
    local backend = real()
    if WakeSync.stand_in then
        for k, v in pairs(WakeSync.stand_in) do
            backend[k] = v
        end
    end
    return backend
end

--- Whether this device can (a PocketBook, with its network agent)
function WakeSync.available()
    return net().available()
end

local session -- the one under way: { ui, connected_at, ticks }

local function stop()
    if session then UIManager:unschedule(session.tick) end
    session = nil
end

--- Under way (for tests)
function WakeSync.active()
    return session ~= nil
end

-- A session for ui: why is "wake" or "book open", for the log
local function start(ui, why)
    if session or not Options.wakeSync() then return end
    local network = net()
    if not network.available() or not Sync.autoSyncs(ui) or network.inUse() then return end

    logger.dbg("pbui: wake sync: on", why)
    local this_session = { ui = ui, started = time.now() }
    session = this_session
    local function elapsed(since)
        return time.to_s(time.now() - since)
    end

    local function settleTick()
        if session ~= this_session then return end
        local connected_for = elapsed(this_session.connected_at)
        if
            connected_for < WakeSync.min_session
            or (network.busy(this_session.ui) and connected_for < WakeSync.max_session)
        then
            UIManager:scheduleIn(WakeSync.settle, this_session.tick)
            return
        end
        logger.dbg("pbui: wake sync: done, turning Wi-Fi off")
        stop()
        network.turnOff()
    end

    local function onSwitch(wifi_on)
        if session ~= this_session then return end
        if not wifi_on then
            logger.dbg(
                "pbui: wake sync: the panel's Wi-Fi is",
                wifi_on == false and "off" or "unknown",
                "- leaving it"
            )
            stop()
            return
        end
        logger.dbg("pbui: wake sync: connecting")
        this_session.connecting = true
        this_session.tick = this_session.connectTick
        network.connect()
        UIManager:scheduleIn(1, this_session.tick)
    end

    local function connectTick()
        if session ~= this_session then return end
        if network.linked() then
            logger.dbg("pbui: wake sync: connected after", elapsed(this_session.started), "s")
            this_session.tick = function() end -- nothing to unschedule while KOReader checks
            network.announce(function()
                if session ~= this_session then return end
                this_session.connected_at = time.now()
                this_session.tick = settleTick
                UIManager:scheduleIn(WakeSync.settle, this_session.tick)
            end)
            return
        end
        if elapsed(this_session.started) >= WakeSync.connect_timeout then
            logger.dbg("pbui: wake sync: no known network, giving up")
            stop()
            network.giveUp()
            return
        end
        UIManager:scheduleIn(1, this_session.tick)
    end

    this_session.connectTick = connectTick
    this_session.tick = function() end -- nothing to unschedule while the agent answers
    network.checkSwitch(onSwitch)
end

--- The device woke. from_panel: it was the system panel closing, not a wake.
function WakeSync.onResume(ui, from_panel)
    if from_panel then return end
    start(ui, "wake")
end

--- A book opened in the reader (ReaderReady)
function WakeSync.onBookOpen(ui)
    start(ui, "book open")
end

-- Ends the session under way, its Wi-Fi off if it got that far
local function finish(why)
    if not session then return end
    local network = net()
    local connected, connecting = session.connected_at ~= nil, session.connecting
    stop()
    if connected or connecting then logger.dbg("pbui: wake sync:", why, "- turning Wi-Fi off") end
    if connected then
        network.turnOff()
    elseif connecting then
        network.giveUp()
    end
end

--- The device is going to sleep (or the panel opening): a connection made here doesn't
--- stay on through it
function WakeSync.onSuspend()
    finish("going to sleep")
end

--- The book is closing (CloseDocument): another book, or KOReader quitting or restarting,
--- which would end the session's ticks with Wi-Fi still on
function WakeSync.onCloseDocument()
    finish("the book's closing")
end

--- The setting, for pbui's settings list (menuitems.lua: Tools > PocketBook UI)
function WakeSync.setting()
    return {
        id = "wake_sync",
        text = _("Sync when the device wakes or a book opens"),
        explanation = _(
            "Briefly connects to Wi-Fi when the device wakes or a book opens, so your sync plugins can sync." -- luacheck: ignore 631
        ),
        get = Options.wakeSync,
        set = Options.setWakeSync,
        available = WakeSync.available,
    }
end

return WakeSync
