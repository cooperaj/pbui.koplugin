--[[--
The firmware's InkView library, for functions KOReader's ffi/inkview doesn't declare.
InkView.load(feature, cdef, symbols) returns the library, or false (off a PocketBook, or a
symbol missing). Detail: SilverBullet Projects/pbui/Structure
]]

local Device = require("device")
local ffi = require("ffi")
local logger = require("logger")

local InkView = {}

local loaded = {} -- feature -> library or false

-- The names of the functions a cdef declares, in order (the identifier before each "(";
-- struct and typedef bodies, in braces, hold no declarations of their own)
local function functionNames(cdef)
    local names = {}
    local outside = cdef:gsub("%b{}", "")
    for name in outside:gmatch("([%a_][%w_]*)%s*%(") do
        table.insert(names, name)
    end
    return names
end

function InkView.load(feature, cdef, symbols)
    local lib = loaded[feature]
    if lib ~= nil then return lib end
    lib = false
    if Device:isPocketBook() then
        local ok, res = pcall(function()
            -- Device-only: ffi/inkview is the PocketBook firmware's library, not in the emulator
            local ffi_inkview = require("ffi/inkview")
            ffi.cdef(cdef)
            for _i, name in ipairs(symbols or functionNames(cdef)) do
                assert(ffi_inkview[name], name)
            end
            return ffi_inkview
        end)
        if ok then
            lib = res
        else
            logger.warn("pbui: no InkView " .. feature .. ":", res)
        end
    end
    loaded[feature] = lib
    return lib
end

return InkView
