--[[
The reader's one active reading mode (ui.pbui.state.mode), if any: note mode or dictionary
mode, which don't run together. Starting one leaves the other.

A mode is { kind, value, exit }: kind is "note" or "dict", value what the mode's own module
gives for its state (NoteMode.state, DictMode.state), exit the function that ends it (given
the ui). The modes pass their own exit when they start, so this needs neither of them.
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
