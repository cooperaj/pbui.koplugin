--[[--
Wraps and replaces KOReader's methods, once each. What's been done lives here, in a weak
table keyed by the object, not as a field on KOReader's object: a reader's objects can go
when it closes, and nothing of KOReader's carries a flag of the plugin's.
]]

local Patch = {}

-- target -> { [id] = original (false if there was none) }; weak keys, so a closed reader's
-- objects can go. The id is the method's name unless a wrap was given another.
local patched = setmetatable({}, { __mode = "k" })

-- Notes the patch, unless target has it already: whether it did
local function claim(target, method, id)
    local key = id or method
    local done = patched[target]
    if not done then
        done = {}
        patched[target] = done
    end
    if done[key] ~= nil then return false end
    done[key] = target[method] or false
    return true
end

--- Replaces target[method] with a function calling fn(original, ...), the original and then
--- the caller's arguments (for a method, its self first). Once per target and method: a
--- second call does nothing and returns false. id: for another wrap of a method that is
--- wrapped already by something else (once per target and id; the default is the method's name).
function Patch.wrap(target, method, fn, id)
    local original = target[method]
    if not claim(target, method, id) then return false end
    target[method] = function(...)
        return fn(original, ...)
    end
    return true
end

--- Replaces target[method] with fn (the original isn't called), once per target and method.
function Patch.replace(target, method, fn)
    if not claim(target, method) then return false end
    target[method] = fn
    return true
end

--- What target[method] was before it was wrapped or replaced (by the wrap with this id), or
--- nil if it wasn't: for what needs the original later, or to see whether it was done.
function Patch.original(target, method, id)
    local done = patched[target]
    return done and done[id or method] or nil
end

--- Puts the original back, so the method can be wrapped or replaced again. For a test to
--- take a patch off; with other wraps of the method on top, theirs go too.
function Patch.restore(target, method)
    local done = patched[target]
    local original = done and done[method]
    if original == nil then return false end
    done[method] = nil
    target[method] = original or nil
    return true
end

return Patch
