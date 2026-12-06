--[[--
Keeps KOReader's per-pixel drawing compiled: undoes LuaJIT blacklisting the small helpers
every pixel of a Lua copy or fill goes through.

Where KOReader's C blitter is off (24-bit PocketBooks: canUseCBB = no), copies and fills
it has no dedicated loop for go a pixel at a time through ffi/blitbuffer.lua's helpers
(BB:getInverse, getPixel, setPixel, Color:invert, ...). Called often from code that
isn't compiled, such a helper gets a trace of its own started in it, which can only abort
("leaving loop in root trace": it returns into its caller's loop), and after enough
aborts LuaJIT blacklists it. Nothing changes at first, as traces already compiled keep
running; but after LuaJIT's next flush (on the device, about once a minute, when its code
area fills) no trace through the helper can be compiled again, so blitDefault's and
paintRect's pixel loops are blacklisted in turn and run in the interpreter: a full-screen
copy takes 15 s in day mode, 38 s in night (48 and 261 ms compiled). jit.flush() doesn't
undo blacklisting; it lasts until KOReader restarts.

JitGuard checks those helpers and loops before the screen is repainted (at most once a
second). If any is blacklisted, it re-enables every function in ffi/blitbuffer.lua
(jit.on unpatches the bytecode) and flushes, so they compile afresh, and logs it.
Re-enabling only the ones found isn't enough: the others still blacklisted get them
blacklisted again at once. A function LuaJIT keeps blacklisting would mean a flush every
check, so heals are at least 10 s apart, doubling (to 10 minutes) while it keeps coming
back.
]]

local Blitbuffer = require("ffi/blitbuffer")
local InfoMessage = require("ui/widget/infomessage")
local Patch = require("pbui/base/patch")
local UIManager = require("ui/uimanager")
local bit = require("bit")
local jutil = require("jit.util")
local logger = require("logger")
local time = require("ui/time")
local vmdef = require("jit.vmdef")

local JitGuard = {}

local OP = {}
for i = 0, #vmdef.bcnames / 6 - 1 do
    OP[vmdef.bcnames:sub(i * 6 + 1, i * 6 + 6):gsub(" +$", "")] = i
end
-- What LuaJIT patches a blacklisted function's head or loop to
local BLACKLISTED = {
    [OP.IFUNCF] = true,
    [OP.IFUNCV] = true,
    [OP.IFORL] = true,
    [OP.IITERL] = true,
    [OP.ILOOP] = true,
}
-- A function's head and its loops, in any of their states (plain, compiled, blacklisted)
local WATCHED_OPS = {}
for _index, base in ipairs { "FUNCF", "FUNCV", "FORL", "ITERL", "LOOP" } do
    for _index, prefix in ipairs { "", "I", "J" } do
        local op = OP[prefix .. base]
        if op then WATCHED_OPS[op] = true end
    end
end

local function opAt(f, pc)
    local ins = jutil.funcbc(f, pc)
    return ins and bit.band(ins, 0xff)
end

-- One of each buffer type, and one colour of each type: their methods are the helpers.
-- The buffers are freed by freeSamples.
local BUFFER_TYPES = {
    Blitbuffer.TYPE_BB4,
    Blitbuffer.TYPE_BB8,
    Blitbuffer.TYPE_BB8A,
    Blitbuffer.TYPE_BBRGB16,
    Blitbuffer.TYPE_BBRGB24,
    Blitbuffer.TYPE_BBRGB32,
}
local function samples()
    local values = {}
    for _index, t in ipairs(BUFFER_TYPES) do
        values[#values + 1] = Blitbuffer.new(1, 1, t)
    end
    for _index, color in ipairs {
        Blitbuffer.Color4L(0),
        Blitbuffer.Color4U(0),
        Blitbuffer.Color8(0),
        Blitbuffer.Color8A(0, 0),
        Blitbuffer.ColorRGB16(0),
        Blitbuffer.ColorRGB24(0, 0, 0),
        Blitbuffer.ColorRGB32(0, 0, 0, 0),
    } do
        values[#values + 1] = color
    end
    return values
end

local function freeSamples(values)
    for i = 1, #BUFFER_TYPES do
        values[i]:free()
    end
end

local function isBlitbufferFunction(f)
    if type(f) ~= "function" then return false end
    local info = debug.getinfo(f, "S")
    return info.what == "Lua" and info.source:find("blitbuffer.lua", 1, true) ~= nil
end

-- The helpers every pixel of a Lua copy or fill goes through, and its pixel loops
JitGuard.WATCHED = {
    "getInverse",
    "getRotation",
    "getPhysicalCoordinates",
    "getPixelP",
    "getPixel",
    "setPixel",
    "setPixelBlend",
    "setPixelMultiply",
    "blitDefault",
    "paintRect",
    "invert",
    "set",
    "blend",
    "mul",
    "getColorRGB24",
    "getColorRGB32",
    "getColor8",
    "getR",
    "getG",
    "getB",
    "getAlpha",
}

-- Every function defined in ffi/blitbuffer.lua: its methods are in ffi metatypes, out of
-- reach but by name, so the names come from the file itself, looked up on a value of
-- every type; the rest from the module's table.
local all_functions
local function allFunctions()
    if all_functions then return all_functions end
    local found, seen = {}, {}
    local function add(f)
        if isBlitbufferFunction(f) and not seen[f] then
            seen[f] = true
            found[#found + 1] = f
        end
    end
    local names = {}
    for _index, name in ipairs(JitGuard.WATCHED) do
        names[name] = true
    end
    local path = package.searchpath("ffi/blitbuffer", package.path)
    if path then
        for line in io.lines(path) do
            local name = line:match("^function [%w_]+_mt%.__index[:.]([%w_]+)")
                or line:match("^[%w_]+_mt%.__index%.([%w_]+)%s*=")
            if name then names[name] = true end
        end
    end
    local values = samples()
    for _index, sample in ipairs(values) do
        for name in pairs(names) do
            local ok, member = pcall(function()
                return sample[name]
            end)
            if ok then add(member) end
        end
    end
    for _name, v in pairs(Blitbuffer) do
        add(v)
    end
    freeSamples(values)
    all_functions = found
    return found
end

-- The watched helpers, and the places of their heads and loops, found once
local watched
local function watchedPlaces()
    if watched then return watched end
    watched = {}
    local seen = {}
    local values = samples()
    for _index, sample in ipairs(values) do
        for _index, name in ipairs(JitGuard.WATCHED) do
            local ok, member = pcall(function()
                return sample[name]
            end)
            if ok and isBlitbufferFunction(member) and not seen[member] then
                seen[member] = true
                local pcs = {}
                local pc = 0
                while true do
                    local op = opAt(member, pc)
                    if not op then break end
                    if WATCHED_OPS[op] then pcs[#pcs + 1] = pc end
                    pc = pc + 1
                end
                local info = debug.getinfo(member, "S")
                watched[#watched + 1] =
                    { f = member, pcs = pcs, name = name .. "@" .. info.linedefined }
            end
        end
    end
    freeSamples(values)
    return watched
end

--- The watched helpers LuaJIT has blacklisted (names with the line they're defined on),
--- or nil if none
function JitGuard.blacklisted()
    local list
    for _index, w in ipairs(watchedPlaces()) do
        for _index, pc in ipairs(w.pcs) do
            if BLACKLISTED[opAt(w.f, pc)] then
                list = list or {}
                list[#list + 1] = w.name
                break
            end
        end
    end
    return list
end

--- Re-enables every function in ffi/blitbuffer.lua and flushes LuaJIT's traces, so they
--- compile afresh. Returns how many functions there were.
function JitGuard.reenable()
    local fns = allFunctions()
    for _index, f in ipairs(fns) do
        jit.on(f)
    end
    jit.flush()
    return #fns
end

-- A message on screen at each heal as well as the log's warning, for chasing what sets it
-- off on a device. Off in releases: a heal is meant to go unnoticed.
JitGuard.NOTIFY = false

local MIN_GAP, MAX_GAP = 10, 600 -- s between heals
local gap = MIN_GAP
local last_check, last_heal

--- Heals if a watched helper is blacklisted, at most once a second and with heals at
--- least `gap` apart. Returns true if it healed.
function JitGuard.check()
    local now = time.to_number(time.now())
    if last_check and now - last_check < 1 then return false end
    last_check = now
    if last_heal and now - last_heal < gap then return false end
    local list = JitGuard.blacklisted()
    if not list then
        if last_heal and now - last_heal > MAX_GAP then gap = MIN_GAP end
        return false
    end
    if last_heal and now - last_heal < 2 * gap then gap = math.min(gap * 2, MAX_GAP) end
    last_heal = now
    local count = JitGuard.reenable()
    logger.warn(
        "pbui: LuaJIT had blacklisted",
        table.concat(list, ", "),
        "- re-enabled",
        count,
        "blitbuffer functions and flushed; next heal at least",
        gap,
        "s on"
    )
    if JitGuard.NOTIFY then
        UIManager:nextTick(function()
            UIManager:show(InfoMessage:new {
                text = "pbui JitGuard healed: " .. table.concat(list, ", ") .. "\n" .. os.date(
                    "%H:%M:%S"
                ),
                timeout = 4,
            })
        end)
    end
    return true
end

--- Checks before each repaint that has something to paint or refresh, once
function JitGuard.install()
    Patch.wrap(UIManager, "_repaint", function(original, um, ...)
        if next(um._dirty) or um._refresh_stack[1] then JitGuard.check() end
        return original(um, ...)
    end)
end

return JitGuard
