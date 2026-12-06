--[[--
The panel's Sync: every sync KOReader's plugins offer, at once. The firmware's Sync button
syncs everything the device syncs; here that's whichever of these plugins is loaded, each
run as its own menu runs it by hand:

- KOReader's progress sync (kosync): push this book's progress
- BookOrbit: sync this book (its progress and annotations)
- Reading statistics, when its cloud sync is set up
- Vocabulary builder, which does nothing unless its cloud sync is set up

Wi-Fi is connected first, once, as each of them would do on its own, so there's at most
one prompt to turn it on.

Those with their own automatic sync (`auto`) also sync by themselves whenever Wi-Fi
connects, which the wake sync (wakesync.lua) relies on.
]]

local Event = require("ui/event")
local NetworkMgr = require("ui/network/manager")

local Sync = {}

Sync.providers = {
    {
        id = "kosync",
        available = function(ui)
            return ui.kosync ~= nil
        end,
        event = function()
            return Event:new("KOSyncPushProgress")
        end,
        -- Queues progress at each sleep, sends it and pulls on NetworkConnected
        auto = function(ui)
            return ui.kosync.settings ~= nil and ui.kosync.settings.auto_sync == true
        end,
    },
    {
        id = "bookorbit",
        available = function(ui)
            return ui.bookorbit ~= nil
        end,
        event = function()
            return Event:new("BookOrbitSyncBook")
        end,
        -- Queues a snapshot at each sleep, sends it and pulls on NetworkConnected
        auto = function(ui)
            return ui.bookorbit.settings ~= nil and ui.bookorbit.settings.auto_sync == true
        end,
    },
    {
        id = "statistics",
        available = function(ui)
            return ui.statistics ~= nil and ui.statistics.canSync ~= nil and ui.statistics:canSync()
        end,
        event = function()
            return Event:new("SyncBookStats", true)
        end,
    },
    {
        id = "vocabbuilder",
        -- Its settings are its own; its sync checks them and does nothing if unset
        available = function(ui)
            return ui.vocabbuilder ~= nil
        end,
        event = function()
            return Event:new("SyncVocabBuilder", false)
        end,
        -- Only worth a button with something else to sync
        quiet = true,
    },
}

--- The providers this reader has.
function Sync.providersFor(ui)
    local list = {}
    for _i, p in ipairs(Sync.providers) do
        if p.available(ui) then table.insert(list, p) end
    end
    return list
end

--- Whether there's anything for a Sync button to do.
function Sync.canSync(ui)
    for _i, p in ipairs(Sync.providersFor(ui)) do
        if not p.quiet then return true end
    end
    return false
end

--- Whether any of them syncs by itself when Wi-Fi connects.
function Sync.autoSyncs(ui)
    for _i, p in ipairs(Sync.providersFor(ui)) do
        if p.auto and p.auto(ui) then return true end
    end
    return false
end

--- Connects to Wi-Fi if need be, then runs each sync.
function Sync.syncAll(ui)
    local providers = Sync.providersFor(ui)
    if #providers == 0 then return end
    NetworkMgr:runWhenConnected(function()
        for _i, p in ipairs(providers) do
            ui:handleEvent(p.event())
        end
    end)
end

return Sync
