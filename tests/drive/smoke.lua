-- Opens the book, screenshots it, taps the middle and screenshots again.
return function(d)
    d.shot("smoke-page")
    d.tap(632, 840)
    d.wait(1)
    d.shot("smoke-tap")
end
