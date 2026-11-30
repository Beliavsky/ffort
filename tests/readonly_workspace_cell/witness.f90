module workspace
    implicit none
    real, pointer :: points(:)
contains
    subroutine configure()
        nullify(points)
        allocate(points(2))
        points(1)=2.0
        points(2)=3.0
    end subroutine
end module

module math
    implicit none
contains
    real function twice(x)
        real, intent(in) :: x
        twice=2.0*x
    end function
end module

program witness
    use workspace
    use math
    implicit none
    integer :: i
    call configure()
    do i=1,2
        print '(f8.2)', twice(points(i))
    end do
end program
