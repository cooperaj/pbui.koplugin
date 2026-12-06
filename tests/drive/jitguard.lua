-- JitGuard (jitguard.lua): a blitbuffer helper LuaJIT has blacklisted is found, and
-- undone: every blitbuffer function re-enabled, the helper compiling again. The helper is
-- blacklisted as on the device: called often from code that isn't compiled.
return function(d)
    local Blitbuffer = require("ffi/blitbuffer")
    local JitGuard = require("pbui/device/jitguard")
    local Patch = require("pbui/base/patch")
    local UIManager = require("ui/uimanager")

    d.check(Patch.original(UIManager, "_repaint"), "checks before repaints")
    d.check(
        JitGuard.blacklisted() == nil,
        "nothing blacklisted at the start: " .. table.concat(JitGuard.blacklisted() or {}, ", ")
    )

    local bb = Blitbuffer.new(4, 4, Blitbuffer.TYPE_BBRGB24)
    local function caller(n)
        local s = 0
        for _count = 1, n do
            s = s + bb:getInverse()
        end
        return s
    end
    jit.off(caller)
    local function blacklist()
        local calls = 0
        while not JitGuard.blacklisted() and calls < 5e6 do
            caller(1000)
            calls = calls + 1000
        end
        return calls, JitGuard.blacklisted()
    end

    local calls, list = blacklist()
    d.check(
        list and table.concat(list, " "):find("getInverse", 1, true),
        "getInverse blacklisted after "
            .. calls
            .. " uncompiled calls: "
            .. table.concat(list or {}, ", ")
    )
    local n = JitGuard.reenable()
    d.check(n > 100, "every blitbuffer function re-enabled: " .. n)
    d.check(
        JitGuard.blacklisted() == nil,
        "nothing blacklisted after: " .. table.concat(JitGuard.blacklisted() or {}, ", ")
    )

    -- And by itself, before a repaint
    blacklist()
    d.check(JitGuard.blacklisted() ~= nil, "blacklisted again")
    d.wait(1.2)
    d.check(JitGuard.check() == true, "check heals it")
    d.check(JitGuard.blacklisted() == nil, "nothing blacklisted after the check")
    bb:free()
end
