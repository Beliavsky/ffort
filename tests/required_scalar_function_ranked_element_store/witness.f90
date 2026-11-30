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
    real :: x(-1:0,5:6), y(2,0:1,-3:-2)
    integer :: i,j,k,l,seed
    seed=3
    do j=5,6
        do i=-1,0
            x(i,j)=next_value(seed)
        end do
    end do
    y=9.0
    k=-3
    l=-2
    y(1,0,k)=next_value(seed)
    y(2,1,l)=next_value(seed)
    print '(8(f5.1,1x),i0)',x(-1,5),x(0,5),x(-1,6),x(0,6),y(1,0,-3),y(2,0,-3),y(1,1,-2),y(2,1,-2),seed
end program
