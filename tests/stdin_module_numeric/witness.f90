module grid_input
    implicit none
    integer :: m
    integer(8) :: n
    real :: c2
contains
    subroutine show_grid()
        print '(i6,1x,i14,1x,f9.3)',m,n,c2
    end subroutine
end module

program main
    use grid_input
    implicit none
    integer :: ios
    real(8) :: scale
    read(*,*,iostat=ios) m,scale,n,c2
    if (ios /= 0) error stop 'first READ failed'
    call show_grid()
    print '(f9.3)',scale
    read(*,*,end=200) m,n,c2
    if (c2 /= 999.0) call show_grid()
200 continue
end program
