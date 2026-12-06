-- The notes tab's filter and sort: the header's buttons; the filter's popup with its counts,
-- each choice showing only its notes, the header's icon following it, the message when
-- none match, and back to All Notes when the tab is shown again; the sort's popup, each
-- order, and By chapter's headings; a dictionary note's row menu.
return function(d)
    local UIManager = require("ui/uimanager")
    local Device = require("device")
    local _ = require("gettext")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local ui = d.reader()
    G_reader_settings:delSetting("pbui_notes_sort")
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end

    -- Four notes on three pages, in two chapters, made at different times
    local function add(page, fields)
        ui:handleEvent(require("ui/event"):new("GotoPage", page))
        d.wait(0.3)
        local xp = ui.document:getXPointer()
        local item =
            { page = xp, pos0 = xp, pos1 = xp, drawer = "lighten", text = "Note on page " .. page }
        for k, v in pairs(fields) do
            item[k] = v
        end
        ui.annotation:addItem(item)
        return item
    end
    add(10, { color = "blue", chapter = "Act I", datetime = "2026-11-20 10:00:00" })
    add(30, { color = "green", chapter = "Act II", datetime = "2026-11-22 10:00:00" })
    add(20, {
        color = "yellow",
        chapter = "Act I",
        note = "A comment.",
        datetime = "2026-11-24 10:00:00",
    })
    add(40, {
        color = "yellow",
        chapter = "Act II",
        note = "1. A meaning.",
        datetime = "2026-11-21 10:00:00",
        pbui_dict = {
            dict = "Test",
            senses = { { text = "A meaning." } },
            note = "1. A meaning.",
        },
    })
    d.wait(0.5)

    ui.pbui:showContents("notes")
    d.wait(1)
    local c = top()
    local notes = c.tabs[3].list
    local buttons = c:headerButtons()
    local Screen = Device.screen
    d.check(
        not (Device:hasColorScreen() and Screen:isColorEnabled()) or c.dithered,
        "a colour screen: the notes' tab refreshed dithered, as Book info's cover"
    )
    d.check(
        #buttons == 3 and buttons[1].id == "filter" and buttons[2].id == "sort",
        "the header's filter, sort and text size"
    )
    d.check(
        buttons[1].icon == "empik_filter" and #notes.rows == 4,
        "All Notes to start with: " .. #notes.rows
    )

    local function tapButton(id)
        for _index, b in ipairs(c:headerButtons()) do
            if b.id == id then d.tap(b.rect.x + b.rect.w / 2, b.rect.y + b.rect.h / 2) end
        end
        d.wait(1)
        return top()
    end
    local function tapChoice(p, text)
        for i, ch in ipairs(p.choices) do
            if ch.text == text then
                local r = p:itemRect(i)
                d.tap(r.x + r.w / 2, r.y + r.h / 2)
                d.wait(1)
                return true
            end
        end
    end

    -- The filter's popup: its choices and counts, All Notes ticked
    local p = tapButton("filter")
    d.check(
        p.name == "pbui_filter_popup" and #p.choices == 5,
        "the filter's popup: " .. tostring(p.name)
    )
    d.check(not p.dithered, "the filter's own popup not dithered (no swatches)")
    d.check(
        p.choices[1].checked
            and p.choices[1].count == 4
            and p.choices[2].count == 2
            and p.choices[3].count == 1
            and p.choices[4].count == 0
            and p.choices[5].count == 1,
        "with counts: 4, 2 highlights, 1 comment, no screenshots, 1 dictionary note"
    )
    d.check(c:headerButtons()[1].inverted, "its button inverted while it's open")
    d.shot("notes-filter")
    tapChoice(p, _("Comments"))
    d.check(
        top() == c and #notes.rows == 1 and notes.rows[1].item.note == "A comment.",
        "Comments: just the comment"
    )
    d.check(
        c:headerButtons()[1].icon == "filtered_comment" and not c:headerButtons()[1].inverted,
        "the header's icon follows it"
    )
    d.shot("notes-filtered")

    -- Highlights (by colour on colour screens). On a tab with colours, refreshes are dithered
    -- (the colour boost, which flashes): not the popups' opening, nor the filter's giving way
    -- to its colours, only the closing
    local refreshes = {}
    local own_refresh = UIManager._refresh
    UIManager._refresh = function(um, mode, region, dither)
        -- A fast refresh isn't dithered on PocketBooks whatever it's asked (the button's
        -- pressed look, on the tab, asks)
        if mode and mode ~= "fast" then table.insert(refreshes, dither and true or false) end
        return own_refresh(um, mode, region, dither)
    end
    local function dithered()
        local n = 0
        for _index, v in ipairs(refreshes) do
            if v then n = n + 1 end
        end
        refreshes = {}
        return n
    end
    p = tapButton("filter")
    tapChoice(p, _("Highlights"))
    if Device:hasColorScreen() then
        local sub = top()
        d.check(sub.name == "pbui_filter_popup" and #sub.choices == 5, "the colours")
        d.check(dithered() == 0, "no dithered refresh opening the popup, nor its sublist")
        tapChoice(sub, _("Blue"))
        d.check(not c.dithered or dithered() > 0, "a dithered refresh as it closes")
        d.check(#notes.rows == 1 and notes.rows[1].item.color == "blue", "blue highlights")
        d.check(type(c:headerButtons()[1].badge) ~= "nil", "the colour's spot on the header's icon")
    else
        d.check(#notes.rows == 2, "the highlights: " .. #notes.rows)
    end
    UIManager._refresh = own_refresh
    -- None to show: the filter's message
    notes:setFilter("highlight", "purple")
    d.wait(0.5)
    d.check(#notes.rows == 0, "no purple highlights")
    d.shot("notes-filter-empty")

    -- Shown again: All Notes
    c:selectTab(1)
    d.wait(0.5)
    c:selectTab(3)
    d.wait(0.5)
    d.check(
        notes.filter == "all" and #notes.rows == 4,
        "All Notes again when the tab's shown again"
    )

    -- The sort's popup: its orders, by page first
    p = tapButton("sort")
    d.check(
        p.name == "pbui_filter_popup" and #p.choices == 5 and p.choices[1].checked,
        "the sort's popup"
    )
    d.shot("notes-sort")
    tapChoice(p, _("By page: 99-1"))
    d.check(notes.rows[1].pageno > notes.rows[4].pageno, "by page, last first")
    p = tapButton("sort")
    tapChoice(p, _("Newest first"))
    d.check(notes.rows[1].item.note == "A comment.", "newest first")
    p = tapButton("sort")
    tapChoice(p, _("Oldest first"))
    d.check(notes.rows[1].item.color == "blue", "oldest first")
    p = tapButton("sort")
    tapChoice(p, _("By chapter"))
    local headings = 0
    for _index, row in ipairs(notes.rows) do
        if row.header then headings = headings + 1 end
    end
    d.check(headings == 2 and notes.rows[1].header == "Act I", "by chapter: two headings")
    d.check(G_reader_settings:readSetting("pbui_notes_sort") == "chapter", "the sort kept")
    d.shot("notes-by-chapter")

    -- In night mode: the popup's fade buffer keeps the inverted flag off (KOReader's C
    -- blitter only works on unflagged buffers: draw.lua), and still shows right: the popup's
    -- white dark, the page beside it faded
    UIManager:broadcastEvent(require("ui/event"):new("ToggleNightMode"))
    d.wait(0.5)
    p = tapButton("filter")
    d.check(
        p.fader.buf and p.fader.buf:getInverse() == 0 and Screen.bb:getInverse() == 1,
        "night mode: the fade's buffer unflagged, the screen's flagged"
    )
    local r0 = p:itemRect(1)
    local raw = Screen.bb:getPixel(r0.x + r0.w - 20, r0.y + 5):getColor8().a
    d.check(255 - raw < 60, "night mode: the popup's white shows dark (" .. (255 - raw) .. ")")
    d.shot("notes-filter-night")
    p:onCancel()
    d.wait(0.5)
    UIManager:broadcastEvent(require("ui/event"):new("ToggleNightMode"))
    d.wait(0.5)

    -- The dictionary note's row: its margin icon's items, then Delete note
    G_reader_settings:delSetting("pbui_notes_sort")
    notes:setFilter("dict", nil)
    d.wait(0.5)
    local drow = notes.rows[1]
    d.hold(600, notes.body.y - notes.scroll.offset + drow.y + 30)
    d.wait(0.8)
    local dm = top()
    local dt = {}
    for _i, ch in ipairs(dm.choices or {}) do
        table.insert(dt, ch.text)
    end
    d.check(
        drow.kind.id == "translation"
            and table.concat(dt, "|") == _("Edit saved translation") .. "|" .. _("Delete note"),
        "the dictionary note's menu: " .. table.concat(dt, "|")
    )
    UIManager:close(dm)
    d.wait(0.5)

    -- Tidy up
    c:onClose()
    G_reader_settings:delSetting("pbui_notes_sort")
    for i = #ui.annotation.annotations, 1, -1 do
        table.remove(ui.annotation.annotations, i)
    end
end
