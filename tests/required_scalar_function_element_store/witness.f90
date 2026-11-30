module generator_api
    implicit none
    interface
        function next_value(seed)
            integer, intent(inout) :: seed
            real :: next_value
        end function
    end interface
end module

function next_value(seed)
    implicit none
    integer, intent(inout) :: seed
    real :: next_value
    seed=seed+1
    next_value=real(seed)*0.5
end function

program consumer
    use generator_api, only: next_value
    implicit none
    real :: x(-1:2)
    integer :: j,seed
    seed=3
    do j=-1,1
        x(j)=next_value(seed)
    end do
    x(2)=next_value(seed)
    print '(4(f5.1,1x),i0)',x,seed
end program
