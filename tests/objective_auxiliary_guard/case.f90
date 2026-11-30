module kinds
    implicit none
    integer, parameter :: sp = kind(1.0)
end module

module auxiliary
    use kinds
    implicit none
contains
    subroutine bad_size(message)
        character(*), intent(in) :: message
        write (*,*) 'Invalid point: ', message
        stop 'bad dimensions'
    end subroutine
end module

program witness
    implicit none
    interface
        function objective(point)
            use kinds; use auxiliary
            implicit none
            real(sp), intent(in) :: point(:)
            real(sp) :: objective
        end function
    end interface
    real :: p(2,3), y(2)
    integer :: i
    p = reshape([1.0, -1.0, 3.0, -2.0, 5.0, -6.0], [2,3])
    do i=1,2
        y(i) = objective(p(i,:))
    end do
    print '(2f8.2)', y
end program

function objective(coordinate)
    use kinds; use auxiliary
    implicit none
    real(sp), intent(in) :: coordinate(:)
    real(sp) :: objective
    if (size(coordinate) /= 3) call bad_size("expected three coordinates")
    objective = sum(coordinate**2)
end function
