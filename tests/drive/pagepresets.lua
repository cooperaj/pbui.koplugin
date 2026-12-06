-- The Page tab's presets as the firmware's (options.lua): a book opened before keeps its
-- own, a new one starts on the middle ones; the middle margins 4% of the
-- width plus dp(9.66); the line spacing 132% of the font size in
-- KOReader's percent of the font's line height; recomputed with the status bar and a new
-- font, still chosen; set through KOReader's own menus, none chosen.
return function(d)
    local Event = require("ui/event")
    local Options = require("pbui/base/options")
    local Theme = require("pbui/base/theme")
    local Screen = require("device").screen
    local ui = d.reader()
    local c = ui.document.configurable
    -- The test book has been opened before (its sidecar): its own margins, none chosen
    d.check(
        Options.margins(ui) == nil and Options.lineSpacing(ui) == nil,
        "a book opened before keeps its own: "
            .. tostring(Options.margins(ui))
            .. ", "
            .. tostring(Options.lineSpacing(ui))
    )
    -- A new one: the middle presets, as the firmware
    ui.pbui:startPresets(ui.doc_settings, false)
    d.wait(1.5)
    d.check(
        Options.margins(ui) == "middle" and Options.lineSpacing(ui) == "middle",
        "a new book on the middle presets: "
            .. tostring(Options.margins(ui))
            .. ", "
            .. tostring(Options.lineSpacing(ui))
    )
    local status_was = Options.statusBar()
    Options.setStatusBar(false)

    Options.setMargins(ui, "middle")
    d.wait(1.5)
    local want = 0.04 * Screen:getWidth() + Theme.dp(9.66)
    local left = Screen:scaleBySize(c.h_page_margins[1])
    d.check(Options.margins(ui) == "middle", "middle margins chosen")
    d.check(
        math.abs(left - want) <= 2,
        string.format("left margin %d px, the firmware's %.0f", left, want)
    )
    -- (Where the text starts isn't checked here: the test book's own CSS indents it. On the
    -- device it's compared with the firmware's page of the same book.)
    d.shot("page-presets-middle")

    Options.setLineSpacing(ui, "middle")
    d.wait(1.5)
    local percent = c.line_spacing
    d.check(
        Options.lineSpacing(ui) == "middle" and percent == Options.lineSpacingPercent(ui, "middle"),
        "middle spacing chosen: " .. tostring(percent) .. "%"
    )
    d.check(
        percent > 90 and percent < 132,
        "in the font's line height, less than 132%: " .. tostring(percent)
    )

    -- The status bar shown: the panel's margins, still the middle ones
    local top_before = c.t_page_margin
    Options.setStatusBar(true)
    ui.pbui.page_lines:relayout()
    d.wait(1.5)
    d.check(
        Options.margins(ui) == "middle" and c.t_page_margin ~= top_before,
        "status bar: the margins recomputed, still middle ("
            .. top_before
            .. " -> "
            .. c.t_page_margin
            .. ")"
    )
    Options.setStatusBar(false)
    ui.pbui.page_lines:relayout()
    d.wait(1.5)

    -- Another font: the spacing recomputed for it, still middle
    local font_was = Options.font(ui)
    local other
    for _index, f in ipairs(Options.fonts(ui)) do
        if f.name ~= font_was and not f.name:match("Mono") and not f.name:match("Symbol") then
            other = f.name
            break
        end
    end
    if other then
        ui:handleEvent(Event:new("SetFont", other))
        d.wait(1.5)
        d.check(
            Options.lineSpacing(ui) == "middle"
                and c.line_spacing == Options.lineSpacingPercent(ui, "middle"),
            "font " .. other .. ": spacing " .. tostring(c.line_spacing) .. "%, still middle"
        )
        ui:handleEvent(Event:new("SetFont", font_was))
        d.wait(1.5)
    end

    -- Set through KOReader's menus: none chosen
    ui:handleEvent(Event:new("SetLineSpace", c.line_spacing + 7))
    c.h_page_margins = { 12, 12 }
    ui:handleEvent(Event:new("SetPageMargins", { 12, c.t_page_margin, 12, c.b_page_margin }))
    d.wait(1.5)
    d.check(
        Options.margins(ui) == nil and Options.lineSpacing(ui) == nil,
        "KOReader's own values: none chosen"
    )
    -- ...and the status bar shown then doesn't bring a preset back
    Options.setStatusBar(true)
    ui.pbui.page_lines:relayout()
    d.wait(1)
    d.check(
        Options.margins(ui) == nil and c.h_page_margins[1] == 12,
        "a preset not in effect stays off"
    )

    Options.setStatusBar(status_was)
    Options.setMargins(ui, "middle")
    Options.setLineSpacing(ui, "middle")
    d.wait(1)
end
