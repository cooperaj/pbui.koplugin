--[[--
KOReader's Wi-Fi on a PocketBook, turned on and off through the firmware's network agent
(netagent.lua) in the background, in place of the backend's own calls
(frontend/device/pocketbook/device.lua's initNetworkManager):

- its turnOnWifi powers the radio (WiFiPower, a second or two) and calls NetConnect,
  which opens the firmware's network dialog and blocks while it's up.
- its turnOffWifi calls NetDisconnect, which holds the UI for seconds.

Only those two are replaced; KOReader's own flow around them (enableWifi, its messages,
the connectivity check that broadcasts NetworkConnected) runs as it always does.

Turning on:
- first, whether the system panel's Wi-Fi switch is on (netagent.lua).
- switch on: the agent joins a known network, polled each second; once linked, KOReader's
  keep-alive (as its own turnOnWifi starts) and its callback, which checks connectivity.
- switch off: KOReader's own toggle, pressed by the user, turns it on and connects, as the
  firmware's apps do when asked to connect. Anything else (a plugin's sync, the
  beforeWifiAction framework) is left without, quietly.
- no known network: the user's toggle falls back to the backend's own, the firmware's
  dialog, to pick one; anything else gives up quietly.

Turning off: the agent drops the connection; the radio goes back to the firmware's idle
and the switch stays as it was. The link takes a few seconds to drop, and KOReader's
isWifiOn reads the link, so until it's down (or disconnect_timeout) isWifiOn says off:
the menu's tick, the panel's tile and the status bar show off from the tap, not on again
a moment later, inviting a second tap that would turn it back on.

Off in the settings (KOReader's Network menu), the backend's own calls run.
]]

local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local NetAgent = require("pbui/netagent")
local time = require("ui/time")
local _ = require("gettext")

local Wifi = {
    -- Seconds
    connect_interactive = 15, -- for the connection, from the user's toggle
    connect_background = 10,  -- for anything else's, shorter so the radio's off before a sleep
    disconnect_timeout = 15,  -- at most, for the link to drop
}

function Wifi.enabled()
    return G_reader_settings:nilOrTrue("pbui_silent_wifi")
end

function Wifi.setEnabled(on)
    G_reader_settings:saveSetting("pbui_silent_wifi", on)
end

function Wifi.available()
    return NetAgent.available()
end

-- Who asked, for the log: the first frame outside KOReader's network code and this file
local function caller()
    for level = 3, 30 do
        local info = debug.getinfo(level, "Sl")
        if not info then break end
        local src = info.short_src or "?"
        if info.what ~= "C" and not src:find("ui/network/", 1, true)
                and not src:find("pbui/wifi.lua", 1, true) then
            return (src:match("[^/]*/[^/]*$") or src) .. ":" .. tostring(info.currentline)
        end
    end
    return "?"
end

local installed = false
local attempt -- the connection under way: a table, replaced or cleared to cancel it

--- Puts these in place of the backend's own, once (each reader's init calls it)
function Wifi.install()
    if installed or not Wifi.available() then return end
    installed = true
    local NetworkMgr = require("ui/network/manager")
    local own_on, own_off, own_is_on = NetworkMgr.turnOnWifi, NetworkMgr.turnOffWifi, NetworkMgr.isWifiOn
    -- The backend's keep-alive, a local of its initNetworkManager: the same closure its
    -- turnOnWifi schedules, so its own unscheduling still finds it
    local keepAlive = require("userpatch").getUpValue(own_on, "keepWifiAlive")
    local leave_switch -- while aborting with the switch off: nothing to disconnect
    local dropping     -- while the link drops after turning off: when to stop waiting

    function NetworkMgr:isWifiOn()
        if dropping then
            if time.now() < dropping and NetAgent.linked() then return false end
            dropping = nil
        end
        return own_is_on(self)
    end

    function NetworkMgr:turnOnWifi(complete_callback, interactive)
        logger.info("pbui: wifi: on asked,", interactive and "by the user" or "in the background",
            "from", caller())
        if not Wifi.enabled() then return own_on(self, complete_callback, interactive) end
        local a = {}
        attempt = a
        dropping = nil
        local started = time.now()
        local function elapsed() return time.to_s(time.now() - started) end
        local note
        if interactive then
            note = InfoMessage:new{ text = _("Connecting to Wi-Fi…") }
            UIManager:show(note)
        end
        local function done()
            attempt = nil
            if note then UIManager:close(note) end
        end
        local limit = interactive and Wifi.connect_interactive or Wifi.connect_background

        local function linkTick()
            if attempt ~= a then return end
            if NetAgent.linked() then
                logger.info("pbui: wifi: connected after", elapsed(), "s")
                done()
                if keepAlive then keepAlive() end
                if complete_callback then complete_callback() end
                return
            end
            if elapsed() < limit then
                UIManager:scheduleIn(1, linkTick)
                return
            end
            done()
            if interactive then
                logger.info("pbui: wifi: no known network, the firmware's dialog")
                own_on(self, complete_callback, interactive)
            else
                logger.info("pbui: wifi: no known network, giving up")
                self:_abortWifiConnection() -- turns Wi-Fi off, below
            end
        end

        local function switchKnown(on)
            if attempt ~= a then return end
            if not on and not interactive then
                logger.info("pbui: wifi: the panel's Wi-Fi is",
                    on == false and "off" or "unknown", "- not connecting")
                done()
                leave_switch = true
                self:_abortWifiConnection()
                leave_switch = nil
                return
            end
            logger.info("pbui: wifi: connecting", on and "" or "(turning the panel's Wi-Fi on)")
            started = time.now()
            NetAgent.connect(not on)
            UIManager:scheduleIn(1, linkTick)
        end

        NetAgent.checkSwitch(switchKnown)
    end

    function NetworkMgr:turnOffWifi(complete_callback)
        logger.info("pbui: wifi: off asked from", caller())
        if not Wifi.enabled() then return own_off(self, complete_callback) end
        attempt = nil
        if keepAlive then UIManager:unschedule(keepAlive) end
        if not leave_switch then
            logger.info("pbui: wifi: disconnecting")
            dropping = time.now() + time.s(Wifi.disconnect_timeout)
            NetAgent.disconnect()
        end
        if complete_callback then complete_callback() end
    end
end

--- KOReader's Network menu entry (main.lua's addToMainMenu), on a device that can
function Wifi.menuItem()
    return {
        text = _("Connect without the network dialog"),
        sorting_hint = "network",
        checked_func = Wifi.enabled,
        callback = function() Wifi.setEnabled(not Wifi.enabled()) end,
        help_text = _([[Turn Wi-Fi on and off in the background, through the system's network agent: a known network is joined without the system's network dialog, and KOReader doesn't freeze while it connects or disconnects. Turning Wi-Fi off leaves the system panel's Wi-Fi switch on.

When Wi-Fi is off in the system panel, KOReader's Wi-Fi toggle turns it on; automatic syncs don't. With no known network in range, the toggle opens the system's network dialog.]]),
    }
end

return Wifi
