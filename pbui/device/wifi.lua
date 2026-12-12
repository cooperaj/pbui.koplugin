--[[--
KOReader's Wi-Fi on a PocketBook, turned on and off through the firmware's network agent
(netagent.lua) in place of the backend's own turnOnWifi / turnOffWifi.
Detail: SilverBullet Projects/pbui/Device integration (Wi-Fi, wake sync and boot page)
]]

local InfoMessage = require("ui/widget/infomessage")
local NetAgent = require("pbui/device/netagent")
local NetworkMgr = require("ui/network/manager")
local Options = require("pbui/base/options")
local Patch = require("pbui/base/patch")
local UIManager = require("ui/uimanager")
local _ = require("pbui/base/l10n")
local dbg = require("dbg")
local logger = require("logger")
local time = require("ui/time")
local userpatch = require("userpatch")

local Wifi = {
    -- Seconds
    connect_interactive = 15, -- for the connection, from the user's toggle
    connect_background = 10, -- for anything else's, shorter so the radio's off before a sleep
    disconnect_timeout = 15, -- at most, for the link to drop
}

function Wifi.available()
    return NetAgent.available()
end

-- Who asked, for the debug log: the first frame outside KOReader's network code and this
-- file. Not looked for unless KOReader's debug logging is on.
local function caller()
    if not dbg.is_on then return "" end
    for level = 3, 30 do
        local info = debug.getinfo(level, "Sl")
        if not info then break end
        local src = info.short_src or "?"
        if
            info.what ~= "C"
            and not src:find("ui/network/", 1, true)
            and not src:find("pbui/device/wifi.lua", 1, true)
        then
            return (src:match("[^/]*/[^/]*$") or src) .. ":" .. tostring(info.currentline)
        end
    end
    return "?"
end

local attempt -- the connection under way: a table, replaced or cleared to cancel it

--- Puts these in place of the backend's own, once (each reader's init calls it)
function Wifi.install()
    if not Wifi.available() then return end
    -- The backend's keep-alive, a local of its initNetworkManager: the same closure its
    -- turnOnWifi schedules, so its own unscheduling still finds it
    local keepAlive = userpatch.getUpValue(NetworkMgr.turnOnWifi, "keepWifiAlive")
    local leave_switch -- while aborting with the switch off: nothing to disconnect
    local dropping -- while the link drops after turning off: when to stop waiting

    Patch.wrap(NetworkMgr, "isWifiOn", function(original, self)
        if dropping then
            if time.now() < dropping and NetAgent.linked() then return false end
            dropping = nil
        end
        return original(self)
    end)

    Patch.wrap(NetworkMgr, "turnOnWifi", function(original, self, complete_callback, interactive)
        logger.dbg(
            "pbui: wifi: on asked,",
            interactive and "by the user" or "in the background",
            "from",
            caller()
        )
        if not Options.silentWifi() then return original(self, complete_callback, interactive) end
        local this_attempt = {}
        attempt = this_attempt
        dropping = nil
        local started = time.now()
        local note
        if interactive then
            note = InfoMessage:new { text = _("Connecting to Wi-Fi…") }
            UIManager:show(note)
        end
        local function done()
            attempt = nil
            if note then UIManager:close(note) end
        end
        local limit = interactive and Wifi.connect_interactive or Wifi.connect_background

        local function linkTick()
            if attempt ~= this_attempt then return end
            if NetAgent.linked() then
                logger.dbg("pbui: wifi: connected after", time.to_s(time.now() - started), "s")
                done()
                if keepAlive then keepAlive() end
                if complete_callback then complete_callback() end
                return
            end
            if time.to_s(time.now() - started) < limit then
                UIManager:scheduleIn(1, linkTick)
                return
            end
            done()
            if interactive then
                logger.dbg("pbui: wifi: no known network, the firmware's dialog")
                original(self, complete_callback, interactive)
            else
                logger.dbg("pbui: wifi: no known network, giving up")
                self:_abortWifiConnection() -- turns Wi-Fi off, below
            end
        end

        local function onSwitch(wifi_on)
            if attempt ~= this_attempt then return end
            if not wifi_on and not interactive then
                logger.dbg(
                    "pbui: wifi: the panel's Wi-Fi is",
                    wifi_on == false and "off" or "unknown",
                    "- not connecting"
                )
                done()
                leave_switch = true
                self:_abortWifiConnection()
                leave_switch = nil
                return
            end
            logger.dbg("pbui: wifi: connecting", wifi_on and "" or "(turning the panel's Wi-Fi on)")
            started = time.now()
            NetAgent.connect(not wifi_on)
            UIManager:scheduleIn(1, linkTick)
        end

        NetAgent.checkSwitch(onSwitch)
    end)

    Patch.wrap(NetworkMgr, "turnOffWifi", function(original, self, complete_callback)
        logger.dbg("pbui: wifi: off asked from", caller())
        if not Options.silentWifi() then return original(self, complete_callback) end
        attempt = nil
        if keepAlive then UIManager:unschedule(keepAlive) end
        if not leave_switch then
            logger.dbg("pbui: wifi: disconnecting")
            dropping = time.now() + time.s(Wifi.disconnect_timeout)
            NetAgent.disconnect()
        end
        if complete_callback then complete_callback() end
    end)
end

--- The setting, for pbui's settings list (menuitems.lua: Tools > PocketBook UI)
function Wifi.setting()
    return {
        id = "silent_wifi",
        text = _("Connect without the network dialog"),
        explanation = _(
            "Turns Wi-Fi on and off in the background. Known networks connect without the network dialog or a wait." -- luacheck: ignore 631
        ),
        get = Options.silentWifi,
        set = Options.setSilentWifi,
        available = Wifi.available,
    }
end

return Wifi
