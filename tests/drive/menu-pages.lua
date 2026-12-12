-- The menu's page numbers as the page counter's: the book's own page labels when they're on
return function(d)
    local BD = require("ui/bidi")
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local Draw = require("pbui/base/draw")
    local Options = require("pbui/base/options")
    local PageLines = require("pbui/reader/pagelines")

    d.wait(0.5)
    local ui = d.reader()
    local doc = ui.document
    -- A stand-in page map (this book hasn't got one): a label every second page from page 1,
    -- "p1", "p2"…, so a page's label is never its own number
    local own_labels, own_map = Options.pageLabels, doc.getPageMap
    local own_last = ui.pagemap.getLastPageLabel
    local count = doc:getPageCount()
    local map = {}
    for page = 1, count, 2 do
        table.insert(map, { label = "p" .. (#map + 1), page = page })
    end
    Options.pageLabels = function()
        return true
    end
    doc.getPageMap = function()
        return map
    end
    ui.pagemap.getLastPageLabel = function()
        return map[#map].label
    end

    -- What the menu paints that reads "a / b"
    local painted = {}
    local own_text = Draw.text
    Draw.text = function(bb, text, ...)
        if type(text) == "string" and text:find(" / ", 1, true) then table.insert(painted, text) end
        return own_text(bb, text, ...)
    end
    local function lastPainted()
        return painted[#painted]
    end

    ui:handleEvent(Event:new("GotoPage", 10))
    d.wait(1)
    local label, total = PageLines.label(ui, 10), PageLines.lastLabel(ui)
    d.check(label == "p5" and total == map[#map].label, "page 10 is p5 of " .. total)
    local counter, counter_total = ui.pbui.page_lines:counter()
    d.check(
        counter == label and counter_total == total,
        "the counter: " .. counter .. " / " .. counter_total
    )

    d.tap(632, 840)
    d.wait(1)
    d.check(
        -- Kept left to right (BD.ltr), as the firmware has it in every language
        lastPainted() == BD.ltr(label .. " / " .. total),
        "the menu's number as the counter's: " .. tostring(lastPainted())
    )

    -- Dragged: the page it would go to, labelled the same way
    d.drag(400, 1553, 900, 1553)
    d.wait(0.5)
    local menu = UIManager._window_stack[#UIManager._window_stack].widget
    local drag_page = menu.drag_page
    d.check(
        drag_page and lastPainted() == BD.ltr(PageLines.label(ui, drag_page) .. " / " .. total),
        "dragged to page " .. tostring(drag_page) .. ": " .. tostring(lastPainted())
    )
    d.release(900, 1553)
    d.wait(1)
    d.tap(632, 700)
    d.wait(1)

    Draw.text = own_text
    Options.pageLabels, doc.getPageMap = own_labels, own_map
    ui.pagemap.getLastPageLabel = own_last
end
