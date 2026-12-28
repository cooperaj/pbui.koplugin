-- Go to page: from the page counter and the menu's page number, typing, the ways out of it
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Options = require("pbui/base/options")
    local Theme = require("pbui/base/theme")
    local Screen = require("device").screen
    local ui = d.reader()
    local lines = ui.pbui.page_lines
    local function find(name)
        for _index, w in ipairs(UIManager._window_stack) do
            if w.widget.name == name then return w.widget end
        end
    end
    local function selector()
        return find("pbui_page_selector")
    end
    local function tapCounter()
        local r = lines.counter_hit
        d.tap(r.x + r.w / 2, r.y + r.h / 2)
        d.wait(0.5)
    end
    local function key(name)
        for _index, k in ipairs(selector().pad) do
            if k.key.digit == name or k.key.id == name then
                d.tap(k.rect.x + k.rect.w / 2, k.rect.y + k.rect.h / 2)
                return
            end
        end
        error("no key " .. name)
    end

    Options.setPages(true)
    ui:handleEvent(Event:new("GotoPage", 19))
    ui.link:onClearLocationStack()
    d.wait(1)
    local count = ui.document:getPageCount()

    -- Beside the counter, a tap goes on to KOReader's bottom menu, as before
    d.tap(Screen:getWidth() - 300, Screen:getHeight() - 30)
    d.wait(1)
    d.check(not selector() and ui.config.config_dialog ~= nil, "beside the counter: not it")
    ui.config:onCloseConfigMenu()
    d.wait(0.5)

    tapCounter()
    local s = selector()
    d.check(s and s.text == "19" and s.selected, "the counter opens it, 19 selected")
    d.check(s.total == "of " .. count, "its total: " .. s.total)
    d.shot("pageselector")
    -- As `stock-quick-page`, at its size
    local first = s.pad[1].rect
    d.check(
        s.bar.y == 982
            and s.pad_y == 1104
            and s.line_x == 1139
            and first.x == 19
            and first.y == 1123
            and first.w == 293
            and first.h == 121,
        "placed as the firmware's: "
            .. table.concat({ s.bar.y, s.pad_y, s.line_x, first.x, first.y, first.w, first.h }, " ")
    )

    -- The first digit replaces the number; delete, empty Enter
    key("4")
    d.check(s.text == "4" and not s.selected, "4 replaces it: " .. s.text)
    key("2")
    d.check(s.text == "42", "then 42: " .. s.text)
    d.shot("pageselector-typed")
    d.touch(first.x + 50, first.y + 50)
    d.shot("pageselector-pressed")
    d.check(s.pressed ~= nil, "a key pressed on touch")
    s:letGoTouch()
    key("delete")
    key("delete")
    key("delete")
    d.check(s.text == "", "deleted")
    key("enter")
    d.check(selector() == s, "Enter with nothing typed does nothing")
    key("4")
    key("0")
    key("enter")
    d.wait(1)
    d.check(not selector() and ui:getCurrentPage() == 40, "to page 40: " .. ui:getCurrentPage())
    local back = ui.pbui.state.jumpback.layout
    d.check(back and back.text == "19", "with the way back to 19")

    -- Past the end: the last page; delete takes all that's selected
    tapCounter()
    key("delete")
    d.check(selector().text == "", "delete with it selected: all gone")
    for _count = 1, 8 do
        key("9")
    end
    d.check(selector().text == "999999", "six digits at most")
    key("enter")
    d.wait(1)
    d.check(ui:getCurrentPage() == count, "past the end: the last page")

    -- Left by × and by the page, staying put
    tapCounter()
    local c = selector().close_rect
    d.tap(c.x + c.w / 2, c.y + c.h / 2)
    d.wait(0.5)
    d.check(not selector() and ui:getCurrentPage() == count, "× closes it")
    tapCounter()
    d.tap(600, 400)
    d.wait(0.5)
    d.check(not selector() and not find("pbui_menu"), "a tap on the page closes it")

    -- From the menu, which comes back, on the new page
    d.tap(632, 840)
    d.wait(1)
    local r = find("pbui_menu").pager_rect
    d.tap(r.x + r.w / 2, r.y + r.h / 2)
    d.wait(1)
    d.check(selector() and not find("pbui_menu"), "the menu's page number opens it")
    key("7")
    key("enter")
    d.wait(1)
    local menu = find("pbui_menu")
    d.check(menu and menu.page == 7 and not selector(), "the menu back, on page 7")
    d.tap(632, 700)
    d.wait(1)

    -- The book's own page numbers: a label's page; past them, the last's
    local own_labels, own_map = Options.pageLabels, ui.document.getPageMap
    local own_last = ui.pagemap.getLastPageLabel
    Options.pageLabels = function()
        return true
    end
    ui.document.getPageMap = function()
        return { { label = "1", page = 1 }, { label = "2", page = 30 }, { label = "3", page = 50 } }
    end
    ui.pagemap.getLastPageLabel = function()
        return "3"
    end
    ui.pagemap.page_labels_cache = nil
    UIManager:setDirty(ui.dialog, "ui")
    d.wait(0.5)
    tapCounter()
    d.check(selector().text == "1" and selector().total == "of 3", "labelled as the counter")
    key("9")
    key("9")
    key("9")
    key("enter")
    d.wait(1)
    d.check(not selector() and ui:getCurrentPage() == 50, "label 999: the last label's page")
    local PageLines = require("pbui/reader/pagelines")
    d.check(PageLines.pageOf(ui, "0") == 1, "label 0: the first label's page")
    tapCounter()
    key("2")
    key("enter")
    d.wait(1)
    d.check(ui:getCurrentPage() == 30, "label 2: page 30: " .. ui:getCurrentPage())
    Options.pageLabels, ui.document.getPageMap = own_labels, own_map
    ui.pagemap.getLastPageLabel = own_last
    ui.pagemap.page_labels_cache = nil

    -- Night mode, opened and toggled over it
    UIManager:setDirty(ui.dialog, "ui")
    d.wait(0.5)
    tapCounter()
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    UIManager:setDirty("all", "full")
    d.wait(0.5)
    d.shot("pageselector-night")
    UIManager:broadcastEvent(Event:new("ToggleNightMode"))
    d.wait(0.5)
    selector():onClose()
    d.wait(0.5)

    -- Turned while it's open: it closes. In landscape, as `stock-quick-page-landscape`
    tapCounter()
    ui:handleEvent(Event:new("SetRotationMode", Screen.DEVICE_ROTATED_CLOCKWISE))
    d.wait(1.5)
    d.check(not selector() and Screen:getWidth() == 1680, "turned: closed")
    tapCounter()
    s = selector()
    first = s.pad[1].rect
    d.shot("pageselector-landscape")
    d.check(
        s.bar.y == 662
            and s.pad_y == 784
            and first.x == 19
            and first.y == 803
            and first.w == 397
            and first.h == 97,
        "landscape, placed as the firmware's: "
            .. table.concat({ s.bar.y, s.pad_y, first.x, first.y, first.w, first.h }, " ")
    )
    s:onClose()
    ui:handleEvent(Event:new("SetRotationMode", Screen.DEVICE_ROTATED_UPRIGHT))
    d.wait(1.5)

    -- No counter, nothing to tap
    Options.setPages(false)
    UIManager:setDirty(ui.dialog, "ui")
    d.wait(0.5)
    d.check(lines.counter_hit == nil and Theme.pager_height > 0, "no counter: no tap area")
    Options.setPages(true)
end
