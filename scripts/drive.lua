--[[
Runs KOReader's emulator with a test script that taps, waits, checks and takes screenshots.
Run it with scripts/drive.sh, not directly: ./luajit drive.lua <script.lua> <book> <shot-dir>
The script returns a function given `d`, run once KOReader's main loop has started; the d.*
functions are documented where defined below. KOReader quits when it ends, or after an error.
]]

local script_path, book, shot_dir = arg[1], arg[2], arg[3]
assert(script_path and book and shot_dir, "usage: drive.lua <script.lua> <book> <screenshot-dir>")
local script = assert(loadfile(script_path))()
local settings_check = dofile((arg[0]:match("(.*/)") or "./") .. "settingscheck.lua")

local function start(UIManager)
    local Event = require("ui/event")
    local Geom = require("ui/geometry")
    local Screen = require("device").screen
    local time = require("ui/time")
    local logger = require("logger")

    local co
    -- Quits as KOReader does: the reader closed first, so its document saves its cache (and
    -- shows the progress) while the screen is still up. Left open, the document's garbage
    -- collection at exit does it, after Device:exit has closed the screen: crengine's
    -- progress callback then draws on a screen buffer that's already been freed, which
    -- crashed one run in a few.
    -- And fails the run if the settings, KOReader's or the book's, hold anything KOReader
    -- would lose or fail to read back as it saves them (settingscheck.lua). checksettings.lua
    -- checks the files once it has.
    local function quit(code)
        local reader = require("apps/reader/readerui").instance
        local doc_settings = reader and reader.doc_settings
        if reader then reader:onClose() end
        local problems = settings_check.problems(G_reader_settings.data, "G_reader_settings")
        if doc_settings then
            for _i, p in ipairs(settings_check.problems(doc_settings.data, "doc_settings")) do
                table.insert(problems, p)
            end
        end
        for _i, p in ipairs(problems) do
            print("drive: check failed: settings: " .. p)
        end
        UIManager:quit(#problems > 0 and 1 or code)
    end
    local function step(...)
        -- No AutoWarmth warning that it might change night mode again: once it's on (the
        -- panel test turns it on), every toggle shows that dialog, which takes the next tap.
        -- Kept off the settings, for this run only; set here, as the reader opens after the
        -- script starts.
        local reader = require("apps/reader/readerui").instance
        if reader and reader.autowarmth then reader.autowarmth.hide_nightmode_warning = true end
        local ok, err = coroutine.resume(co, ...)
        if not ok then
            -- selene's std lacks io.stderr's methods
            -- selene: allow(incorrect_standard_library_use)
            io.stderr:write("drive: ", tostring(err), "\n", debug.traceback(co), "\n")
            quit(1)
        elseif coroutine.status(co) == "dead" then
            quit()
        end
    end

    local function gesture(ges)
        ges.time = time.now()
        UIManager:sendEvent(Event:new("Gesture", ges))
    end
    local function point(x, y)
        return Geom:new { x = x, y = y, w = 0, h = 0 }
    end

    local d = {}
    --- Pauses the script for `seconds`, while KOReader runs.
    function d.wait(seconds)
        UIManager:scheduleIn(seconds, step)
        coroutine.yield()
    end
    --- A finger coming down (KOReader's "touch", before it knows what the gesture will be).
    function d.touch(x, y)
        gesture { ges = "touch", pos = point(x, y) }
        d.wait(0.3)
    end
    --- A tap at x, y.
    function d.tap(x, y)
        gesture { ges = "tap", pos = point(x, y) }
        d.wait(0.5)
    end
    --- A long press at x, y, then its release.
    function d.hold(x, y)
        gesture { ges = "hold", pos = point(x, y) }
        d.wait(0.2)
        gesture { ges = "hold_release", pos = point(x, y) }
        d.wait(0.5)
    end
    -- A long press held down, and let go, for looking at what shows in between
    local press_x, press_y
    --- A long press held down, not yet let go, for looking at what shows in between.
    function d.press(x, y)
        press_x, press_y = x, y
        gesture { ges = "hold", pos = point(x, y) }
        d.wait(0.5)
    end
    --- Moves a held press to x, y, as KOReader's does: with where it started and how far from it.
    function d.hold_move(x, y)
        gesture {
            ges = "hold_pan",
            pos = point(x, y),
            start_pos = point(press_x or x, press_y or y),
            relative = { x = x - (press_x or x), y = y - (press_y or y) },
        }
        d.wait(0.5)
    end
    --- Lets go of a held press at x, y.
    function d.lift(x, y)
        gesture { ges = "hold_release", pos = point(x, y) }
        d.wait(0.5)
    end
    --- A pan from (x0, y0) to (x1, y1), still held: no release.
    function d.drag(x0, y0, x1, y1)
        local steps = 5
        for i = 1, steps do
            local x = x0 + (x1 - x0) * i / steps
            local y = y0 + (y1 - y0) * i / steps
            -- As KOReader's gesture detector sends them: relative to where it started
            gesture {
                ges = "pan",
                pos = point(x, y),
                start_pos = point(x0, y0),
                relative = { x = x - x0, y = y - y0 },
            }
            d.wait(0.1)
        end
    end
    --- n pans at once, as a backlog of input would arrive, with no waiting between them.
    function d.burst(x0, y0, x1, y1, n)
        for i = 1, n do
            gesture {
                ges = "pan",
                pos = point(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n),
                relative = { x = (x1 - x0) / n, y = (y1 - y0) / n },
            }
        end
    end
    --- Lets go of a drag at x, y.
    function d.release(x, y)
        gesture { ges = "pan_release", pos = point(x, y) }
        d.wait(0.5)
    end
    --- A pan and its release: d.drag, then d.release at the end.
    function d.pan(x0, y0, x1, y1)
        d.drag(x0, y0, x1, y1)
        d.release(x1, y1)
    end
    --- A quick drag: `pans` pans (optional), then a swipe from (x0, y0) to (x1, y1).
    function d.swipe(x0, y0, x1, y1, pans)
        for i = 1, pans or 0 do
            local x = x0 + (x1 - x0) * i / (pans * 2)
            local y = y0 + (y1 - y0) * i / (pans * 2)
            gesture {
                ges = "pan",
                pos = point(x, y),
                start_pos = point(x0, y0),
                relative = { x = x - x0, y = y - y0 },
            }
            d.wait(0.05)
        end
        local dx, dy = x1 - x0, y1 - y0
        local direction = math.abs(dx) >= math.abs(dy) and (dx > 0 and "east" or "west")
            or (dy > 0 and "south" or "north")
        gesture {
            ges = "swipe",
            pos = point(x0, y0),
            end_pos = point(x1, y1),
            direction = direction,
            distance = math.sqrt(dx * dx + dy * dy),
        }
        d.wait(0.5)
    end
    --- A hold, a drag while held, and its release.
    function d.hold_drag(x0, y0, x1, y1)
        gesture { ges = "hold", pos = point(x0, y0) }
        d.wait(0.2)
        local steps = 5
        for i = 1, steps do
            gesture {
                ges = "hold_pan",
                pos = point(x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps),
                relative = { x = (x1 - x0) / steps, y = (y1 - y0) / steps },
            }
            d.wait(0.1)
        end
        gesture { ges = "hold_release", pos = point(x1, y1) }
        d.wait(0.5)
    end
    --- The open ReaderUI, to check its state.
    function d.reader()
        return require("apps/reader/readerui").instance
    end
    --- Fails the run with `message` unless `condition` holds; prints it otherwise.
    function d.check(condition, message)
        if not condition then error("check failed: " .. message, 2) end
        print("drive: ok: " .. message)
    end
    --- Saves the screen as <screenshot-dir>/<name>.png.
    function d.shot(name)
        UIManager:forceRePaint()
        local path = shot_dir .. "/" .. name .. ".png"
        Screen:shot(path)
        print("drive: " .. path)
    end
    --- Copies a file the run made (an image, say) to <screenshot-dir>/<name>.png.
    function d.copy(path, name)
        local to = shot_dir .. "/" .. name .. ".png"
        require("ffi/util").copyFile(path, to)
        print("drive: " .. to)
    end
    --- Taps a dialog's i-th button (its cells[i].rel), then waits `seconds` (1 s unless said):
    --- pbmessage's questions, commondialog.
    function d.button(dialog, i, seconds)
        local r = dialog:abs(dialog.cells[i].rel)
        d.tap(r.x + r.w / 2, r.y + r.h / 2)
        d.wait(seconds or 1)
    end
    --- Runs fn with Streamline interactions off (the skippable prompts shown), then puts the
    --- setting back as it was.
    function d.withPrompts(fn)
        local was = G_reader_settings:readSetting("pbui_streamline")
        G_reader_settings:saveSetting("pbui_streamline", false)
        local ok, err = pcall(fn)
        if was == nil then
            G_reader_settings:delSetting("pbui_streamline")
        else
            G_reader_settings:saveSetting("pbui_streamline", was)
        end
        if not ok then error(err, 0) end
    end
    --- Writes to KOReader's log, prefixed "drive:".
    function d.log(...)
        logger.info("drive:", ...)
    end

    co = coroutine.create(function()
        script(d)
    end)
    -- Give the book time to open and draw first
    UIManager:scheduleIn(2, step)
end

-- Start the script once UIManager's loop starts
local real_require = require
local hooked = false
function require(name) -- luacheck: ignore
    local module = real_require(name)
    if name == "ui/uimanager" and not hooked then
        hooked = true
        local run = module.run
        module.run = function(self, ...)
            start(self)
            return run(self, ...)
        end
    end
    return module
end

-- KOReader's reader.lua reads arg as the command line
-- selene: allow(mixed_table, incorrect_standard_library_use)
arg = { [0] = "reader.lua", book } -- luacheck: ignore
dofile("reader.lua")
