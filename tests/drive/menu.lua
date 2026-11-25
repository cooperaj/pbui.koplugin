-- The menu: open it, drag the slider (held, then let go), close it.
return function(d)
    d.tap(632, 840)
    d.wait(1)
    d.shot("menu")
    d.drag(400, 1553, 900, 1553)
    d.wait(0.5)
    d.shot("menu-dragging")
    d.release(900, 1553)
    d.shot("menu-after-slider")
    d.tap(632, 700)
    d.wait(1)
    d.shot("menu-closed")
end
