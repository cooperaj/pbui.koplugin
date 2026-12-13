--[[
What would make KOReader lose or fail to read a settings file (settings.reader.lua, a book's
sidecar), for the tests: drive.lua checks the live settings as each run quits, and
scripts/checksettings.lua the files the run left. KOReader saves with frontend/dump.lua, which
writes a function as "function: 0x...", which doesn't parse (the 0.10.0-beta corruption: a
function as a key), NaN and inf as nan and inf, which read back as nil, a loop as nil, and
userdata as nothing at all, which doesn't parse either.
]]

local M = {}

local function describe(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

local function badNumber(n)
    return n ~= n or n == math.huge or n == -math.huge
end

--- Problems in data (a settings table), as strings naming where; label names the table.
--- Empty if KOReader would write it and read it back as it is.
function M.problems(data, label)
    local found = {}
    local function walk(t, path, seen)
        if seen[t] then
            table.insert(found, path .. ": a loop back to an enclosing table")
            return
        end
        seen[t] = true
        for k, v in pairs(t) do
            local kt = type(k)
            local here = path .. "[" .. describe(k) .. "]"
            if kt ~= "string" and kt ~= "number" then
                table.insert(found, path .. ": a " .. kt .. " as a key (" .. describe(k) .. ")")
            elseif kt == "number" and badNumber(k) then
                table.insert(found, path .. ": " .. describe(k) .. " as a key")
            end
            local vt = type(v)
            if vt == "table" then
                walk(v, here, seen)
            elseif vt == "number" then
                if badNumber(v) then table.insert(found, here .. ": " .. describe(v)) end
            elseif vt ~= "string" and vt ~= "boolean" then
                table.insert(found, here .. ": a " .. vt .. " as a value")
            end
        end
        seen[t] = nil
    end
    if type(data) ~= "table" then
        table.insert(found, label .. ": not a table (" .. type(data) .. ")")
    else
        walk(data, label, {})
    end
    return found
end

--- A settings file read as KOReader reads it (dofile). Returns its table, or nil and why.
function M.read(path)
    local ok, stored = pcall(dofile, path)
    if not ok then return nil, tostring(stored) end
    if type(stored) ~= "table" then return nil, "returns " .. type(stored) .. ", not a table" end
    return stored
end

return M
