--[[
The reader's one active reading mode (ui.pbui.state.mode), if any: note or dictionary mode.
A mode is { kind, value, exit }: kind "note" or "dict", value the mode's own state, exit the
function that ends it (given the ui). Starting one leaves the other.
Detail: SilverBullet Projects/pbui/Structure (Base helpers)
]]

local ReadingMode = {}

--- The mode's value if the active mode is kind, else nil
function ReadingMode.valueOf(ui, kind)
    local mode = ui.pbui.state.mode
    if mode and mode.kind == kind then return mode.value end
end

--- Makes kind the active mode, leaving the one that was on if it's another kind
--- (exit_fn(ui) is that mode's own exit)
function ReadingMode.start(ui, kind, value, exit_fn)
    local state = ui.pbui.state
    local current = state.mode
    if current and current.kind ~= kind then current.exit(ui) end
    state.mode = { kind = kind, value = value, exit = exit_fn }
end

--- Clears the active mode if it's kind (the mode's own exit calls this)
function ReadingMode.clear(ui, kind)
    local state = ui.pbui.state
    if state.mode and state.mode.kind == kind then state.mode = nil end
end

return ReadingMode
