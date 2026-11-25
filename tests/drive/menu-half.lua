-- The menu at half size (run with DRIVE_W=632 DRIVE_H=840 DRIVE_DPI=150).
return function(d)
    d.tap(316, 420)
    d.wait(1)
    d.shot("menu-half")
end
