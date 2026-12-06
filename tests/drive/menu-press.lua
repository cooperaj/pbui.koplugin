-- The menu's toolbar buttons show pressed as the finger comes down, act on the tap, and let
-- go of a touch that becomes something else.
return function(d)
    local Event = require("ui/event")
    local UIManager = require("ui/uimanager")
    local function top()
        return UIManager._window_stack[#UIManager._window_stack].widget
    end
    local function centre(r)
        return r.x + r.w / 2, r.y + r.h / 2
    end

    d.tap(632, 840)
    d.wait(1)
    local menu = top()
    local rects = {}
    for _index, b in ipairs(menu.top_buttons) do
        rects[b.id] = b.rect
    end

    -- Each of the toolbar's buttons, pressed on touch; a drag off it lets go
    for _index, id in ipairs { "back", "contents", "search", "bookmark" } do
        local x, y = centre(rects[id])
        d.touch(x, y)
        d.check(menu.pressed == id, id .. " pressed on touch: " .. tostring(menu.pressed))
        if id == "search" then d.shot("menu-press-search") end
        d.drag(x, y, x, y + 300)
        d.check(menu.pressed == nil, id .. " let go by a drag")
        d.release(x, y + 300)
    end

    -- A swipe and a hold let go too, and a touch alone after a while
    local x, y = centre(rects.contents)
    d.touch(x, y)
    d.swipe(x, y, x + 400, y)
    d.check(menu.pressed == nil, "let go by a swipe")
    d.touch(x, y)
    d.hold(x, y)
    d.check(menu.pressed == nil, "let go by a hold")
    d.touch(x, y)
    d.wait(3.2)
    d.check(menu.pressed == nil, "a touch alone let go")
    d.check(UIManager:isWidgetShown(menu), "menu still open")

    -- Nothing under the touch: nothing pressed
    d.touch(632, 840)
    d.check(
        menu.pressed == nil and UIManager:isWidgetShown(menu),
        "touch on the page: nothing pressed"
    )

    -- Touched, then tapped: the bookmark's action, the menu closed
    local marked = d.reader().view.dogear_visible
    x, y = centre(rects.bookmark)
    d.touch(x, y)
    d.tap(x, y)
    d.check(
        not UIManager:isWidgetShown(menu) and menu.pressed == nil,
        "menu closed by the bookmark"
    )
    d.check(d.reader().view.dogear_visible ~= marked, "bookmark toggled")
    d.reader():handleEvent(Event:new("ToggleBookmark"))
    d.wait(0.5)

    -- The title: pressed on touch (inverted), and the plugin's Book info tab on the tap
    d.tap(632, 840)
    d.wait(1)
    menu = top()
    x, y = centre(menu.title_rect)
    d.touch(x, y)
    d.check(menu.pressed == "title", "title pressed on touch")
    d.shot("menu-press-title")
    d.tap(x, y)
    d.wait(1)
    local contents = top()
    d.check(
        not UIManager:isWidgetShown(menu)
            and contents.tabs
            and contents.tabs[contents.current].id == "info",
        "the title opens the Contents screen's book info"
    )
    d.shot("menu-press-title-info")
    contents:onClose()
    d.wait(1)

    -- A tap with no touch before it still shows the press, as before
    d.tap(632, 840)
    d.wait(1)
    menu = top()
    x, y = centre(rects.search)
    d.tap(x, y)
    d.check(not UIManager:isWidgetShown(menu), "search opened from a tap alone")
    d.shot("menu-press-search-open")
end
