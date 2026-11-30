program scale_edits
    implicit none
    real :: x(4)
    x=[1.25,0.03125,-4.5,0.0]
    write(*,'(f8.2,/,1p,4e16.6,/,1p,4e16.6)') 2.5,x,-x
    write(*,'(2f8.2,/,1p2e16.6,0p,2e16.6)') 2.5,-2.5,x
    write(*,'(i2,+1p,e16.6,-1p,e16.6)') 7,x(1),x(2)
    write(*,'(f8.2,1p,(2e16.6))') 2.5,x
end program
