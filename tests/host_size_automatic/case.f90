module shape_api
    implicit none
contains
    subroutine tally(p,y,answer)
        real, intent(inout) :: p(:,:)
        real, intent(in) :: y(:)
        integer, intent(out) :: answer
        answer = child()
    contains
        integer function child()
            real :: first(size(p,2)), second(size(y))
            first = 1.0
            second = 1.0
            child = size(first) + 10*size(second)
        end function
    end subroutine
end module

program witness
    use shape_api, only: tally
    implicit none
    real :: p(2,3), y(4), empty(0)
    integer :: answer
    p = 0.0
    y = 2.0
    call tally(p,y,answer)
    print '(i3)', answer
    call tally(p,empty,answer)
    print '(i3)', answer
end program
