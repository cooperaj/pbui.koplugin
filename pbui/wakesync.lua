--[[--
Sync on wake, on a PocketBook: a Wi-Fi connection made when the device wakes, for the
sync plugins' own automatic sync (sync.lua's `auto`), and dropped again after.

A PocketBook is read as read, sleep, read: a book is rarely closed, so syncs tied to
closing it rarely run. Syncing as the device goes to sleep doesn't work either: the
firmware sleeps as the cover closes, mid-connect, and the connect fails. So the sync waits
for the wake: what the plugins queued at the sleep (KOReader's progress sync and BookOrbit
both do, with their automatic sync on) goes out then, and they pull what's new.

On a wake with Wi-Fi off:
- first, whether the system panel's Wi-Fi switch is on: `netagent status`, in the
  background, read when it's written. The switch off stops the agent (`nagtpid=0`);
  on, it stays running while the radio idles. Off, or no answer, and the wake is left
  alone: starting the agent would turn the switch back on.
- the firmware's network agent joins a known network, all in the background
  (`netagent net on; netagent connect_silent`, what the silent connect runs), polled each
  second. Never `netagent wifi on`/`off` nor WiFiPower: those are the system panel's
  Wi-Fi switch, the user's to set. Nor the firmware's connects on KOReader's side: they can block for half a minute,
  while the screen keeps the sleep image. Nor its network dialog: a known network or
  nothing.
- once connected, KOReader's connectivity check announces it: NetworkConnected, on which
  those plugins send what they queued and pull, each as its own settings say. Nothing
  is run by hand, so nothing prompts.
- once that's quiet (BookOrbit's sync queue empty, and a few seconds for the syncs that
  give no sign), the agent disconnects, in the background, and the radio goes back to the
  firmware's idle (driver unloaded, the panel's switch still on). Not KOReader's
  turnOffWifi: its NetDisconnect holds the UI for seconds, and a userpatch replacing it
  may switch the panel's Wi-Fi off.
- going to sleep before then turns it off at once, so it isn't left on all night.

Not on the system panel's wake (its Suspend and Resume aren't a sleep, systempanel.lua),
nor when Wi-Fi is already on or connecting, which is someone else's, nor without a plugin
whose automatic sync is on. Off in the settings
(KOReader's Network menu), nothing of this runs.
]]

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Sync = require("pbui/sync")
local time = require("ui/time")

local WakeSync = {
    -- Seconds; tests shorten them
    switch_timeout = 5,   -- for the agent's status, from the wake
    connect_timeout = 20, -- for the connection, from the wake
    min_session = 8,      -- after connecting, for the syncs that give no sign they're done
    settle = 2,           -- between checks that everything's done
    max_session = 90,     -- after connecting, whatever's still going
}

local NETAGENT = "/ebrmain/bin/netagent"

-- What the network agent said, and the radio's state, logged while this is new
local function agentLog()
    return require("datastorage"):getDataDir() .. "/pbui-wakesync-netagent.log"
end

local function statusFile()
    return require("datastorage"):getDataDir() .. "/pbui-wakesync-status.txt"
end

local function radioState()
    local f = io.open("/sys/class/net/eth0/flags", "r")
    if not f then return "eth0 gone" end
    local flags = f:read("*l")
    f:close()
    return "eth0 present, flags " .. tostring(flags)
end

-- The agent drops the connection; never waited on (it can take seconds to unload the
-- driver). Not `net off`/`wifi off`: the panel's switch stays as the user set it.
local function disconnect()
    logger.info("pbui: wake sync: disconnecting,", radioState())
    os.execute("(" .. NETAGENT .. " disconnect) >>'" .. agentLog() .. "' 2>&1 &")
end

--- The firmware and KOReader's network, as this uses them; tests replace any of these
--- through WakeSync.stand_in.
local function real()
    local NetworkMgr = require("ui/network/manager")
    return {
        available = function()
            return Device:isPocketBook() and Device:hasWifiToggle()
                and require("libs/libkoreader-lfs").attributes(NETAGENT, "mode") == "file"
        end,
        -- `netagent status` prints and exits, but isn't waited on either
        askSwitch = function()
            os.remove(statusFile())
            os.execute("(" .. NETAGENT .. " status) >'" .. statusFile() .. "' 2>&1 &")
        end,
        -- The panel's switch: true, false, or nil while the status isn't written yet
        switchOn = function()
            local f = io.open(statusFile(), "r")
            if not f then return nil end
            local text = f:read("*a")
            f:close()
            local pid = text:match("nagtpid=(%d+)")
            if not pid or not text:find("wifiready=") then return nil end -- still writing
            return pid ~= "0"
        end,
        -- Someone else's connection, or one on its way
        inUse = function()
            return NetworkMgr.pending_connection or NetworkMgr:isConnected()
        end,
        connect = function()
            NetworkMgr.pending_connection = true
            -- The agent can stay running as the resident process: never wait on it
            logger.info("pbui: wake sync: before connecting,", radioState())
            os.execute("(" .. NETAGENT .. " net on; " .. NETAGENT .. " connect_silent) >'"
                .. agentLog() .. "' 2>&1 &")
        end,
        linked = function()
            local C = require("ffi").C
            return require("bit").band(require("ffi/inkview").QueryNetwork(), C.NET_CONNECTED) ~= 0
        end,
        -- KOReader's check, which broadcasts NetworkConnected and clears pending_connection
        announce = function(callback)
            NetworkMgr:scheduleConnectivityCheck(callback)
        end,
        giveUp = function()
            NetworkMgr:unscheduleConnectivityCheck()
            NetworkMgr.pending_connection = false
            disconnect()
        end,
        -- Less KOReader's NetworkDisconnecting: that has plugins push one more sync over a
        -- connection about to go
        turnOff = function()
            disconnect()
            UIManager:broadcastEvent(Event:new("NetworkDisconnected"))
            UIManager:scheduleIn(10, function()
                logger.info("pbui: wake sync: 10 s after disconnecting,", radioState())
            end)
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
    local r = real()
    if WakeSync.stand_in then
        for k, v in pairs(WakeSync.stand_in) do r[k] = v end
    end
    return r
end

--- On by default, where it can run at all
function WakeSync.enabled()
    return G_reader_settings:nilOrTrue("pbui_wake_sync")
end

function WakeSync.setEnabled(on)
    G_reader_settings:saveSetting("pbui_wake_sync", on)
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

--- The device woke. from_panel: it was the system panel closing, not a wake.
function WakeSync.onResume(ui, from_panel)
    if session or from_panel or not WakeSync.enabled() then return end
    local n = net()
    if not n.available() or not Sync.autoSyncs(ui) or n.inUse() then return end

    local s = { ui = ui, started = time.now() }
    session = s
    local function elapsed(since)
        return time.to_s(time.now() - since)
    end

    local function settleTick()
        if session ~= s then return end
        local up = elapsed(s.connected_at)
        if up < WakeSync.min_session or (n.busy(ui) and up < WakeSync.max_session) then
            UIManager:scheduleIn(WakeSync.settle, s.tick)
            return
        end
        logger.info("pbui: wake sync: done, turning Wi-Fi off")
        stop()
        n.turnOff()
    end

    local function switchTick()
        if session ~= s then return end
        local on = n.switchOn()
        if on then
            logger.info("pbui: wake sync: connecting")
            s.connecting = true
            s.tick = s.connectTick
            n.connect()
            UIManager:scheduleIn(1, s.tick)
            return
        end
        if on == false or elapsed(s.started) >= WakeSync.switch_timeout then
            logger.info("pbui: wake sync: the panel's Wi-Fi is",
                on == false and "off" or "unknown", "- leaving it")
            stop()
            return
        end
        UIManager:scheduleIn(0.2, s.tick)
    end

    local function connectTick()
        if session ~= s then return end
        if n.linked() then
            logger.info("pbui: wake sync: connected after", elapsed(s.started), "s")
            s.tick = function() end -- nothing to unschedule while KOReader checks
            n.announce(function()
                if session ~= s then return end
                s.connected_at = time.now()
                s.tick = settleTick
                UIManager:scheduleIn(WakeSync.settle, s.tick)
            end)
            return
        end
        if elapsed(s.started) >= WakeSync.connect_timeout then
            logger.info("pbui: wake sync: no known network, giving up;", radioState())
            stop()
            n.giveUp()
            return
        end
        UIManager:scheduleIn(1, s.tick)
    end

    s.connectTick = connectTick
    s.tick = switchTick
    n.askSwitch()
    UIManager:scheduleIn(0.2, s.tick)
end

--- The device is going to sleep (or the panel opening): a connection made here doesn't
--- stay on through it
function WakeSync.onSuspend()
    if not session then return end
    local n = net()
    local connected, connecting = session.connected_at ~= nil, session.connecting
    stop()
    if connected or connecting then
        logger.info("pbui: wake sync: going to sleep, turning Wi-Fi off")
    end
    if connected then n.turnOff() elseif connecting then n.giveUp() end
end

--- KOReader's Network menu entry (main.lua's addToMainMenu), on a device that can
function WakeSync.menuItem()
    local _ = require("gettext")
    return {
        text = _("Sync when the device wakes"),
        sorting_hint = "network",
        checked_func = WakeSync.enabled,
        callback = function() WakeSync.setEnabled(not WakeSync.enabled()) end,
        help_text = _([[When the device wakes with Wi-Fi off, connect to a known network in the background so that sync plugins with automatic sync on (progress sync, BookOrbit) can sync, then turn Wi-Fi off again.]]),
    }
end

return WakeSync
