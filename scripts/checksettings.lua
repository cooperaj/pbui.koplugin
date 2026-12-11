--[[
Checks a settings file a test run left (settings.reader.lua, a book's sidecar) against its
copy from before the run: that KOReader can read it back, that it holds nothing it would lose
the next time it saves (scripts/settingscheck.lua), and that none of the settings it had are
gone, other than pbui's own (pbui_*), which the tests set and clear. Prints each problem as
"check failed: ..." and exits 1 if there is one. Called by scripts/test.sh.

    luajit scripts/checksettings.lua <after> [before]
]]

local here = arg[0]:match("(.*/)") or "./"
local check = dofile(here .. "settingscheck.lua")

local after_path, before_path = arg[1], arg[2]
assert(after_path, "usage: checksettings.lua <after> [before]")
local name = after_path:match("[^/]+/[^/]+$") or after_path

local problems = {}
local after, err = check.read(after_path)
if not after then
    table.insert(problems, name .. ": KOReader can't read it back: " .. err)
else
    for _i, p in ipairs(check.problems(after, name)) do
        table.insert(problems, p)
    end
    local before = before_path and check.read(before_path)
    if before then
        for k in pairs(before) do
            if after[k] == nil and not (type(k) == "string" and k:match("^pbui_")) then
                table.insert(
                    problems,
                    name .. ": [" .. tostring(k) .. "] was there before the run, and is gone"
                )
            end
        end
    end
end

for _i, p in ipairs(problems) do
    print("check failed: " .. p)
end
os.exit(#problems == 0 and 0 or 1)
