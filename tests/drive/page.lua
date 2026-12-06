-- The reading page's lines: the page counter by default; the status bar and pages left
-- from the Display tab, with the text making room; the status bar's handle opens the
-- panel; KOReader's status bar only when asked for. KOReader may reopen the book after it's
-- laid out again (its background rendering), so the reader is looked up each time.
return function(d)
    local Options = require("pbui/base/options")
    local Theme = require("pbui/base/theme")
    local UIManager = require("ui/uimanager")
    local ui = setmetatable({}, {
        __index = function(_table, k)
            return d.reader()[k]
        end,
    })
    -- As a new user has them
    Options.setPages(true)
    Options.setPagesLeft(false)
    Options.setStatusBar(false)
    G_reader_settings:saveSetting("pbui_koreader_footer", false)
    Options.applyKoreaderFooter(d.reader(), true)
    ui.pbui.page_lines:relayout()
    d.wait(2)
    d.check(not ui.view.footer_visible, "KOReader's status bar hidden")
    d.shot("page")

    local function margins()
        local m = {}
        m.top = ui.document._document:getIntProperty("crengine.page.margin.top")
        m.bottom = ui.document._document:getIntProperty("crengine.page.margin.bottom")
        return m
    end
    local before = margins()
    local Screen = require("device").screen
    local function bookTop()
        return Screen:scaleBySize(ui.document.configurable.t_page_margin)
    end
    local book_top_before = bookTop()

    -- Status bar and pages left, from the Display tab
    d.tap(632, 840)
    d.wait(1)
    d.tap(212, 1320) -- Settings
    d.wait(1)
    d.tap(492, 1140) -- Display
    d.wait(1)
    d.tap(1120, 1362) -- Status Bar
    d.wait(2)
    d.tap(1120, 1480) -- Pages left
    d.wait(2)
    d.check(Options.statusBar() and Options.pagesLeft(), "status bar and pages left on")
    local after = margins()
    -- The status bar's room, and the book's own top margin as the middle preset has it with
    -- the status bar (options.lua: the firmware's "pager-panel" 2.4% for "pager"'s 3%)
    local room = Theme.status_bar_height + Theme.line + bookTop() - book_top_before
    d.check(
        after.top == before.top + room,
        "room for the status bar: " .. before.top .. " to " .. after.top
    )
    d.check(after.bottom == before.bottom, "the page line's room unchanged: " .. after.bottom)
    d.tap(632, 400) -- close the sheet
    d.wait(1)
    d.shot("page-status-bar")

    -- The handle opens the system panel; its edge pixels as before, a pixel past them not
    local Geom = require("ui/geometry")
    local hit = ui.pbui.page_lines:handleHit()
    local function inHandle(x, y)
        return Geom:new({ x = x, y = y, w = 0, h = 0 }):intersectWith(hit)
    end
    d.check(
        inHandle(hit.x + 1, 0) and inHandle(hit.x + hit.w - 1, hit.y + hit.h - 2),
        "the handle's first and last pixels"
    )
    d.check(not inHandle(hit.x, 5) and not inHandle(hit.x + hit.w, 5), "and not the ones beside")
    d.tap(632, 30)
    d.wait(1.5)
    local panel
    for _index, w in ipairs(UIManager._window_stack) do
        if w.widget.name == "pbui_panel" then panel = w.widget end
    end
    d.check(panel ~= nil, "panel open from the status bar")
    d.shot("page-panel")
    if panel then panel:onClose() end
    d.wait(1)

    -- Elsewhere on the bar, a tap doesn't turn the page
    local page = d.reader():getCurrentPage()
    d.tap(1000, 30)
    d.wait(1)
    d.check(d.reader():getCurrentPage() == page, "status bar tap didn't turn the page")

    -- KOReader's status bar, under the page line
    Options.setKoreaderFooter(d.reader(), true)
    d.wait(2)
    d.check(ui.view.footer_visible, "KOReader's status bar shown")
    d.shot("page-koreader-footer")

    -- Back as they were
    Options.setKoreaderFooter(d.reader(), false)
    Options.setStatusBar(false)
    Options.setPagesLeft(false)
    ui.pbui.page_lines:relayout()
    d.wait(2)
    d.check(not ui.view.footer_visible, "KOReader's status bar hidden again")
    d.check(margins().top == before.top, "status bar's room given back")
end
