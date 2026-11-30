module vector_api
    implicit none
    interface
        function update(x,scale)
            real, intent(inout) :: x(:)
            real, intent(in) :: scale
            real :: update(size(x))
        end function
    end interface
end module

function update(x,scale)
    implicit none
    real, intent(inout) :: x(:)
    real, intent(in) :: scale
    real :: update(size(x))
    x=x*scale
    update=x+1.0
end function

program demo
    use vector_api, only: update
    implicit none
    real :: x(3), y(5)
    x=[1.0,2.0,3.0]
    y=-1.0
    y(2:4)=update(x,2.0)
    if(any(x/=[2.0,4.0,6.0])) error stop 1
    if(any(y/=[-1.0,3.0,5.0,7.0,-1.0])) error stop 2
    print '(2i6)', int(sum(x)),int(sum(y))
end program
