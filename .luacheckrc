std = "luajit"
-- ignore implicit self
self = false

read_globals = {
    "G_reader_settings",
    "G_defaults",
}

-- Unused arguments are checked (the default; `unused_args = true` would cancel the patterns
-- below in luacheck 1.2). A name starting with _ is a value on purpose unused (`_index`,
-- `_args`): exempt from the unused and used-with-unused-hint warnings (21x) and from
-- loop-variable shadowing (423)
ignore = { "21./_.*", "423/_.*" }

-- Line length. A translated message stays one literal so gettext extracts it, so a line
-- holding a long one carries `-- luacheck: ignore 631`
max_line_length = 100
max_comment_line_length = 100

-- Test data: dictionary entries and a quoted passage, as the sources give them
files["tests/drive/dictionary.lua"] = { ignore = { "631" } }
files["tests/drive/notes.lua"] = { ignore = { "631" } }
