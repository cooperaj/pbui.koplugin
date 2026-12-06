-- The Contents screen's notes tab: a highlight and a note, opening and closing them, all at
-- once, and going to one from its page (without KOReader's marker).
return function(d)
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local ui = d.reader()

    -- None yet: the empty message
    ui.pbui:showContents("notes")
    d.wait(1)
    local c = top()
    d.check(c.name == "pbui_contents" and c.current == 3, "notes open")
    d.check(#c.tabs[3].list.rows == 0, "no notes yet")
    d.shot("notes-empty")
    c:onClose()
    d.wait(0.5)

    -- A highlight here and a note a few pages on
    local first_page = ui:getCurrentPage()
    local xp = ui.document:getXPointer()
    ui.annotation:addItem {
        page = xp,
        pos0 = xp,
        pos1 = xp,
        drawer = "lighten",
        color = "yellow",
        text = "Two households, both alike in dignity, in fair Verona, where we lay our scene, from ancient grudge break to new mutiny",
    }
    ui:handleEvent(require("ui/event"):new("GotoPage", first_page + 3))
    d.wait(0.5)
    local xp2 = ui.document:getXPointer()
    ui.annotation:addItem {
        page = xp2,
        pos0 = xp2,
        pos1 = xp2,
        drawer = "lighten",
        color = "blue",
        text = "A pair of star-cross'd lovers take their life",
        note = "The prologue tells the whole story.",
    }
    ui:handleEvent(require("ui/event"):new("GotoPage", first_page + 10))
    d.wait(0.5)

    ui.pbui:showContents("notes")
    d.wait(1)
    c = top()
    local notes = c.tabs[3].list
    d.check(#notes.rows == 2, "two notes: " .. #notes.rows)
    d.check(
        notes.rows[1].kind.id == "highlight" and notes.rows[2].kind.id == "comment",
        "a highlight and a note"
    )
    d.shot("notes")

    -- A tap opens a row; its height grows
    local row = notes.rows[2]
    local closed_h = row.h
    local ry = notes.body.y - notes.scroll.offset + row.y
    d.tap(600, ry + 50)
    d.wait(1)
    d.check(notes.open[row.item] and row.h > closed_h, "opened: " .. closed_h .. " to " .. row.h)
    d.shot("notes-open")

    -- Expand all, then Collapse all
    local b = notes:buttonRect()
    d.tap(b.x + 100, b.y + 50)
    d.wait(1)
    d.check(notes.open[notes.rows[1].item] and notes.open[notes.rows[2].item], "all open")
    d.shot("notes-expanded")
    d.tap(b.x + 100, b.y + 50)
    d.wait(1)
    d.check(not notes.open[notes.rows[1].item] and not notes.open[notes.rows[2].item], "all closed")

    -- A long press on a row: the stock popup beside it, its kind's items and Delete note
    ry = notes.body.y - notes.scroll.offset + notes.rows[2].y
    -- Its pressed frame first, briefly
    local frames = {}
    local own_press = c.pressWith
    c.pressWith = function(self, set, rect, action)
        table.insert(frames, rect)
        return own_press(self, set, rect, action)
    end
    d.hold(600, ry + 40)
    d.wait(0.5)
    c.pressWith = own_press
    d.check(
        #frames == 1 and frames[1].y <= ry + 40 and frames[1].y + frames[1].h >= ry + 40,
        "the row's frame flashed first"
    )
    d.check(notes.pressed == nil, "and gone again")
    local menu = top()
    local _ = require("gettext")
    local function texts(m)
        local t = {}
        for _i, ch in ipairs(m.choices or {}) do
            table.insert(t, ch.text)
        end
        return table.concat(t, "|")
    end
    d.check(
        menu.name == "pbui_choice"
            and texts(menu)
                == table.concat({ _("Edit comment"), _("Delete comment"), _("Delete note") }, "|"),
        "the comment's menu: " .. texts(menu)
    )
    d.check(
        menu.row and menu.pointer_y >= ry and menu.pointer_y <= ry + notes.rows[2].h,
        "pointing at the row"
    )
    d.shot("notes-row-menu")
    UIManager:close(menu)
    d.wait(0.5)

    -- The highlight's: Add comment, Delete note (no Rename quote)
    local hrow = notes.rows[1]
    d.hold(600, notes.body.y - notes.scroll.offset + hrow.y + 40)
    d.wait(0.8)
    menu = top()
    d.check(
        texts(menu) == table.concat({ _("Add comment"), _("Delete note") }, "|"),
        "the highlight's menu: " .. texts(menu)
    )
    UIManager:close(menu)
    d.wait(0.5)

    -- The comment's Delete note: with the firmware's prompts (Streamline interactions off)
    -- asked first, "Delete note, are you sure?" CANCEL | OK
    d.withPrompts(function()
        local function deleteNote()
            ry = notes.body.y - notes.scroll.offset + notes.rows[2].y
            d.hold(600, ry + 40)
            d.wait(0.8)
            menu = top()
            local item = menu:itemRect(#menu.choices)
            d.tap(item.x + 100, item.y + item.h / 2)
            d.wait(1)
            local q = top()
            d.check(
                q.name == "pbui_question" and q.text == _("Delete note, are you sure?"),
                "Delete note: asked"
            )
            return q
        end
        d.button(deleteNote(), 1, 1.2)
        d.check(top() == c and #notes.rows == 2 and #ui.annotation.annotations == 2, "CANCEL: kept")
        d.button(deleteNote(), 2, 1.2)
        d.check(
            top() == c and #notes.rows == 1 and #ui.annotation.annotations == 1,
            "OK: deleted, the list redrawn"
        )
    end)
    d.shot("notes-deleted")

    -- The page goes to the note, without KOReader's marker (a black box at the line; the
    -- firmware has none): no marker position in its GotoXPointer
    local marker
    local own_goto = ui.rolling.onGotoXPointer
    ui.rolling.onGotoXPointer = function(r, xp_, marker_xp)
        marker = marker_xp
        return own_goto(r, xp_, marker_xp)
    end
    local p = notes.rows[1].page_rect
    d.tap(p.x + p.w - 20, p.y + p.h / 2)
    d.wait(1.5)
    ui.rolling.onGotoXPointer = own_goto
    d.check(marker == nil, "no marker on the line")
    d.check(top() ~= c, "closed after going to the note")
    d.check(
        ui:getCurrentPage() == first_page,
        "on the note's page: " .. ui:getCurrentPage() .. " vs " .. first_page
    )

    -- Tidy up
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
end
