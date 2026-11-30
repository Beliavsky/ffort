program witness
    implicit none
    interface
        function objective(point)
            implicit none
            real, intent(in) :: point(:)
            real :: objective
        end function
    end interface
    real :: p(2,3), y(2)
    integer :: i
    p = reshape([1.0, -1.0, 3.0, -2.0, 5.0, -6.0], [2,3])
    do i=1,2
        y(i) = objective(point=p(i,:))
    end do
    print '(2f8.2)', y
end program

function objective(coordinate)
    implicit none
    real, intent(in) :: coordinate(:)
    real :: objective
    objective = sum(coordinate**2)
end function
