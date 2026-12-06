--[[--
The PocketBook firmware's network agent (/ebrmain/bin/netagent), as wakesync.lua and wifi.lua
use it: always in the background, never waited on. Its commands come from strings(1).
Detail: SilverBullet Projects/pbui/Device integration (Wi-Fi, wake sync and boot page)
]]

local Device = require("device")
local UIManager = require("ui/uimanager")
local bit = require("bit")
local ffi = require("ffi")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local time = require("ui/time")

local NetAgent = {
    switch_timeout = 5, -- seconds, for the agent's status; tests shorten it
}

local PATH = "/ebrmain/bin/netagent"
local STATUS = "/tmp/pbui-netagent-status"

local function run(commands, out)
    local parts = {}
    for i, c in ipairs(commands) do
        parts[i] = PATH .. " " .. c
    end
    os.execute("(" .. table.concat(parts, "; ") .. ") >" .. (out or "/dev/null") .. " 2>&1 &")
end

local available
--- A PocketBook with the agent
function NetAgent.available()
    if available == nil then
        available = Device:isPocketBook()
            and Device:hasWifiToggle()
            and lfs.attributes(PATH, "mode") == "file"
    end
    return available
end

-- The status asked for: the switch, or nil while it isn't written yet
local function readStatus()
    local file = io.open(STATUS, "r")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    local pid = text:match("nagtpid=(%d+)")
    if not pid or not text:find("wifiready=") then return nil end -- still writing
    return pid ~= "0"
end

local known -- the switch, as last answered
local waiting -- the callbacks of the check under way

--- The panel's Wi-Fi switch as last answered: true, false, or nil before any answer
function NetAgent.switchState()
    return known
end

--- Asks the agent for the panel's Wi-Fi switch; callback(on) once it answers: true,
--- false, or nil if it doesn't within switch_timeout. A check already under way is shared.
function NetAgent.checkSwitch(callback)
    if waiting then
        table.insert(waiting, callback)
        return
    end
    waiting = { callback }
    os.remove(STATUS)
    run({ "status" }, STATUS)
    local started = time.now()
    local function tick()
        local wifi_on = readStatus()
        if wifi_on == nil and time.to_s(time.now() - started) < NetAgent.switch_timeout then
            UIManager:scheduleIn(0.2, tick)
            return
        end
        if wifi_on ~= nil then known = wifi_on end
        logger.dbg(
            "pbui: netagent: the panel's Wi-Fi is",
            wifi_on == nil and "unknown (no answer)" or wifi_on and "on" or "off"
        )
        local callbacks = waiting
        waiting = nil
        for _index, cb in ipairs(callbacks) do
            cb(wifi_on)
        end
    end
    UIManager:scheduleIn(0.2, tick)
end

--- Joins a known network, without the firmware's dialog. switch_on: turn the panel's
--- switch on first (only ever for the user's own toggle)
function NetAgent.connect(switch_on)
    known = true -- either way, the agent's started
    if switch_on then
        run { "wifi on", "net on", "connect_silent" }
    else
        run { "net on", "connect_silent" }
    end
end

--- Connected
function NetAgent.linked()
    local C = ffi.C
    -- Device-only: ffi/inkview is the PocketBook firmware's library, not in the emulator
    return bit.band(require("ffi/inkview").QueryNetwork(), C.NET_CONNECTED) ~= 0
end

--- Drops the connection; the radio goes back to the firmware's idle, the switch as it was
function NetAgent.disconnect()
    run { "disconnect" }
end

return NetAgent
