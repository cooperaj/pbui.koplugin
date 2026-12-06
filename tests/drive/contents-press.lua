-- The Contents screen's controls show pressed as the finger comes down (Overlay:controlAt),
-- act on the tap, and let go of a touch that becomes a drag. The tabs show no press, as
-- the firmware's.
return function(d)
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function centre(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end
    local function touchTap(r)
        local x, y = centre(r)
        d.touch(x, y)
        d.tap(x, y)
    end

    d.tap(632, 840)
    d.wait(1)
    d.tap(170, 185) -- contents, in the menu's toolbar
    d.wait(1)
    local c = top()
    d.check(c.name == "pbui_contents" and c.current == 1, "contents open")

    -- The back chevron, pressed on touch; a drag lets go
    local x, y = centre(c.back_rect)
    d.touch(x, y)
    d.check(c.pressed_back == true, "back pressed on touch")
    d.shot("contents-press-back")
    d.drag(x, y, x + 300, y)
    d.check(c.pressed_back == nil, "back let go by a drag")
    d.release(x + 300, y)

    -- A chapter's row: not pressed on touch (a scroll so often starts there), but on the tap
    local list = c.tabs[1].list
    local i = 1
    while list:rowRect(i).y < list.body.y do
        i = i + 1
    end
    local r = list:rowRect(i)
    d.touch(r.x + 600, r.y + 50)
    d.check(list.pressed == nil and c.touched == nil, "a row not pressed on touch")
    d.drag(r.x + 600, r.y + 50, r.x + 600, r.y + 400)
    d.release(r.x + 600, r.y + 400)
    d.wait(0.5)
    -- Its ＋, a part of the row: the same
    for j, row in ipairs(list.rows_cache) do
        local rr = list:rowRect(j)
        if row.has_children and rr.y >= list.body.y then
            d.touch(rr.x + 100, rr.y + 50)
            d.check(list.pressed == nil and c.touched == nil, "a row's ＋ not pressed on touch")
            break
        end
    end
    d.wait(3.2)

    -- Expand all: pressed on touch, acts on the tap
    local rows = #list.rows_cache
    local button = list:buttonRect()
    x, y = centre(button)
    d.touch(x, y)
    d.check(list.pressed_button == true, "Expand all pressed on touch")
    d.shot("contents-press-button")
    d.tap(x, y)
    d.wait(0.5)
    d.check(
        list.pressed_button == nil and #list.rows_cache > rows,
        "expanded: " .. rows .. " to " .. #list.rows_cache
    )

    -- A page button (the list now overflows)
    d.check(list.page_buttons ~= nil, "page buttons shown")
    local before = list.scroll.offset
    x, y = centre(list.page_buttons.down)
    d.touch(x, y)
    d.check(list.pressed_page == "down", "page down pressed on touch")
    d.tap(x, y)
    d.wait(0.5)
    d.check(list.pressed_page == nil and list.scroll.offset > before, "a screenful down")

    -- A tab: no press, chosen on the tap
    local notes_tab = c.tabs[3]
    x, y = centre(notes_tab.rect)
    d.touch(x, y)
    d.check(c.touched == nil, "a tab shows no press")
    d.tap(x, y)
    d.wait(0.5)
    d.check(c.current == 3, "the notes tab chosen")

    -- The notes' header buttons: the sort popup, then the text size panel and its buttons
    local function header(id)
        for _index, b in ipairs(c:headerButtons()) do
            if b.id == id then return b end
        end
    end
    x, y = centre(header("sort").rect)
    d.touch(x, y)
    d.check(c.pressed_header == "sort", "sort pressed on touch")
    d.shot("contents-press-sort")
    d.tap(x, y)
    d.wait(1)
    d.check(top() ~= c and c.pressed_header == nil, "the sort popup open")
    local popup = top()
    if popup.onClose then
        popup:onClose()
    else
        UIManager:close(popup)
    end
    d.wait(1)
    d.check(top() == c, "popup closed")

    x, y = centre(header("font").rect)
    d.touch(x, y)
    d.check(c.pressed_header == "font", "text size pressed on touch")
    d.tap(x, y)
    d.wait(0.5)
    local panel = c.size_panel
    d.check(panel ~= nil, "the text size panel open")
    local size = c.tabs[3].list:textSize()
    x, y = centre(panel.plus_rect)
    d.touch(x, y)
    d.check(panel.pressed == "plus", "plus pressed on touch")
    d.shot("contents-press-plus")
    d.tap(x, y)
    d.wait(0.5)
    d.check(panel.pressed == nil and c.tabs[3].list:textSize() == size + 1, "a size bigger")
    -- The panel takes every tap over the header and the tabs: a tab under it isn't chosen
    d.tap(centre(c.tabs[1].rect))
    d.wait(0.5)
    d.check(c.current == 3 and c.size_panel == panel, "a tab under the panel not chosen")
    -- The back chevron is under the panel: its close button takes the touch
    x, y = centre(panel.close_rect)
    d.touch(x, y)
    d.check(
        panel.pressed == "close" and c.pressed_back == nil,
        "the panel's close pressed, not back"
    )
    d.tap(x, y)
    d.wait(0.5)
    d.check(c.size_panel == nil and c.tabs[3].list:textSize() == size, "closed, the size as it was")

    -- Book info: CHOOSE ACTION and its page buttons
    d.tap(centre(c.tabs[4].rect))
    d.wait(1)
    local info = c.tabs[4].list
    d.check(c.current == 4, "book info chosen")
    local heart_x, heart_y = centre(info.heart_rect)
    d.touch(heart_x, heart_y)
    d.check(c.touched == nil and info.pressed == nil, "the heart shows no press on touch")
    d.drag(heart_x, heart_y, heart_x, heart_y + 100)
    d.release(heart_x, heart_y + 100)
    d.wait(0.5)
    x, y = centre(info.button)
    d.touch(x, y)
    d.check(info.pressed == "action", "CHOOSE ACTION pressed on touch")
    d.shot("contents-press-action")
    d.drag(x, y, x, y - 300)
    d.check(info.pressed == nil, "CHOOSE ACTION let go by a drag")
    d.release(x, y - 300)
    d.wait(0.5)
    if info.page_buttons then
        info.scroll.offset = 0
        c:redraw()
        d.wait(0.5)
        x, y = centre(info.page_buttons.down)
        d.touch(x, y)
        d.check(info.pressed_page == "down", "book info's page down pressed on touch")
        d.tap(x, y)
        d.wait(0.5)
        d.check(info.pressed_page == nil and info.scroll.offset > 0, "book info a screenful down")
    end

    -- Back, touched then tapped: closed
    touchTap(c.back_rect)
    d.wait(0.5)
    d.check(not UIManager:isWidgetShown(c) and c.pressed_back == nil, "closed by back")
end
