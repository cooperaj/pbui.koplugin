std = "luajit"
-- ignore implicit self
self = false

read_globals = {
    "G_reader_settings",
    "G_defaults",
}

-- Unused arguments: off for now.
unused_args = false
-- Switched on in 7.1, with names starting with _ exempt:
-- unused_args = true
-- ignore = { "212/_.*" }

-- Line length. A translated message stays one literal so gettext extracts it, so a line
-- holding a long one carries `-- luacheck: ignore 631`
max_line_length = 100
max_comment_line_length = 100

-- Test data: dictionary entries and a quoted passage, as the sources give them
files["tests/drive/dictionary.lua"] = { ignore = { "631" } }
files["tests/drive/notes.lua"] = { ignore = { "631" } }
