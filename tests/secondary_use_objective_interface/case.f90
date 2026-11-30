module kinds
    implicit none
    integer, parameter :: sp = kind(1.0)
end module

module auxiliary
    use kinds
    implicit none
contains
    real(sp) function unrelated(x)
        real(sp), intent(in) :: x
        unrelated = 2.0_sp*x
    end function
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

function objective(point)
    use kinds
    implicit none
    real(sp), intent(in) :: point(:)
    real(sp) :: objective
    objective = sum(point**2)
end function
