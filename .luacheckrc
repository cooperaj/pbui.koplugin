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

-- Line length: off for now.
max_line_length = false
max_comment_line_length = false
-- Switched on in 2.2:
-- max_line_length = 100
-- max_comment_line_length = 100
