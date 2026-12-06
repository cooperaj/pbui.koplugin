-- The note kinds' table (docs/note-kinds.json, rendered by scripts/render-note-kinds.py)
-- against notekinds.lua: for a note of each kind, the margin icon's and the notes tab row's
-- menus (NoteKinds.menu, then Delete note), note mode's mark menu (View comment or
-- Comment, Clean), the selection popup's bin (on every mark) and what the eraser does, as the table
-- says. The other places (taps, the Bookmarks tab, the preview) are checked by their own tests.
return function(d)
    local JSON = require("json")
    local Annotations = require("pbui/notes/annotations")
    local NoteKinds = require("pbui/notes/notekinds")

    local here = debug.getinfo(1, "S").source:match("^@(.*)/tests/drive/[^/]*$")
    local f = assert(io.open(here .. "/docs/note-kinds.json"))
    local doc = JSON.decode(f:read("*a"))
    f:close()

    -- A note of each kind, as its fields make it (the kinds go by nothing else)
    local word = { pos0 = "/body/p[1]/text().0", pos1 = "/body/p[1]/text().4", text = "word" }
    local notes = {
        highlight = { drawer = "lighten", text = "word" },
        comment = { drawer = "lighten", text = "word", note = "A comment." },
        translation = {
            drawer = "lighten",
            text = "word",
            note = "n",
            pbui_dict = {
                senses = { { text = "a sense" } },
                context = { before = "", word = "word", after = "" },
                note = "n",
            },
        },
        snapshot = { page = word.pos0, pbui_snapshot = { word = word } },
        snapshot_comment = {
            drawer = "lighten",
            text = "word",
            note = "A comment.",
            pbui_snapshot = { word = word, own_anchor = true },
        },
    }

    -- An item's text as the menus show it: without the table's marks and what follows a colon
    local MARKS = { "*", "†", "‡", "≠" }
    local function plain(text)
        text = text:gsub(":.*$", "")
        local again = true
        while again do
            again = false
            text = text:gsub("%s+$", "")
            for _index, m in ipairs(MARKS) do
                if text:sub(-#m) == m then
                    text = text:sub(1, -#m - 1)
                    again = true
                end
            end
        end
        return text
    end
    local function items(cell)
        local out = {}
        for _index, t in ipairs(cell.items or {}) do
            table.insert(out, plain(t))
        end
        return out
    end
    local function has(list, text)
        for _index, t in ipairs(list) do
            if t == text then return true end
        end
        return false
    end

    for id, item in pairs(notes) do
        local cells = doc.cells[id]
        d.check(NoteKinds.of(item) and NoteKinds.of(item).id == id, id .. ": its kind")
        for _index, place in ipairs { "icon", "row" } do
            local got = {}
            if cells[place].items then
                for _index, entry in ipairs(NoteKinds.menu(item, place, true)) do
                    table.insert(got, entry.text)
                end
                table.insert(got, "Delete note")
            end
            local want = items(cells[place])
            d.check(
                table.concat(got, "|") == table.concat(want, "|"),
                id
                    .. " "
                    .. place
                    .. ": "
                    .. table.concat(got, "|")
                    .. " (table: "
                    .. table.concat(want, "|")
                    .. ")"
            )
        end
        -- Note mode's mark menu and the popup, for a note that's a mark
        if item.drawer then
            local mark = items(cells.mark)
            local label = NoteKinds.markViews(item) and "View comment" or "Comment"
            d.check(mark[2] == label, id .. " mark: " .. label)
            d.check(has(mark, "Clean"), id .. " mark: Clean")
            d.check(has(items(cells.popup), "Bin"), id .. " popup: the bin")
            local erase = items(cells.eraser)[1]
            d.check(
                (erase:find("^Asked first") ~= nil) == NoteKinds.hasContent(item),
                id .. " eraser: " .. erase
            )
        else
            d.check(
                items(cells.eraser)[1] == "Not touched",
                id .. " eraser: not a mark, not touched"
            )
        end
        d.check(
            Annotations.hasComment(item) == (item.note ~= nil and id ~= "highlight"),
            id .. ": hasComment"
        )
    end
end
