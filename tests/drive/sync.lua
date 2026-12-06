-- The panel's Sync runs every sync plugin the reader has, once connected.
return function(d)
    local UIManager = require("ui/uimanager")
    local Sync = require("pbui/device/sync")
    local ui = d.reader()
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end

    local names = {}
    for _index, p in ipairs(Sync.providersFor(ui)) do
        table.insert(names, p.id)
    end
    d.log("sync providers:", table.concat(names, ", "))
    d.check(Sync.canSync(ui), "something to sync here: " .. table.concat(names, ", "))

    -- Record what the reader is asked to do, without letting it go to the network
    local seen = {}
    local handleEvent = ui.handleEvent
    ui.handleEvent = function(self, event)
        if event.handler and event.handler:match("Sync") then
            seen[event.handler] = true
            return true
        end
        return handleEvent(self, event)
    end

    d.tap(632, 840)
    d.tap(632, 60)
    d.wait(0.5)
    local panel = top()
    local cell
    for _index, c in ipairs(panel.shortcut_cells) do
        if c.shortcut.id == "sync" then cell = c end
    end
    d.check(cell ~= nil, "the panel has Sync")
    d.tap(cell.icon.x + 50, cell.icon.y + 50)
    d.wait(1)
    ui.handleEvent = handleEvent
    -- Close whatever the network manager may have shown
    for _count = 1, 3 do
        local w = top()
        if w.name ~= "ReaderUI" and w.onClose then
            w:onClose()
            d.wait(0.3)
        end
    end
    for _index, p in ipairs(Sync.providersFor(ui)) do
        local handler = p.event().handler
        d.check(seen[handler], p.id .. " was asked to sync (" .. handler .. ")")
    end
end
