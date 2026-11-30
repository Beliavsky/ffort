program lengths
    implicit none
    CHARACTER text(2)*1
    character(len=3) :: glyph(2)*1, label, empty*0
    text = ['a','b']
    glyph = ['x','y']
    label = 'QRS'
    empty = 'Z'
    print '(5i4)',size(text),len(text(1)),len(glyph(1)),len(label),len(empty)
    print '(5a)',text(1),text(2),glyph(1),glyph(2),label
end program
