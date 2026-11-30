module sampled_points
    implicit none
    interface sequence
        module procedure make_points
    end interface
contains
    function make_points(first,step,n)
        real, intent(in) :: first,step
        integer, intent(in) :: n
        real :: make_points(n)
        integer :: j
        do j=1,n
            make_points(j)=first+step*(j-1)
        end do
    end function
end module

module sample_api
    implicit none
    interface
        subroutine estimate(map,lo,hi,value,level)
            real, intent(in) :: lo,hi
            real, intent(inout) :: value
            integer, intent(in) :: level
            interface
                function map(x)
                    real, intent(in) :: x(:)
                    real :: map(size(x))
                end function
            end interface
        end subroutine
    end interface
end module

subroutine estimate(map,lo,hi,value,level)
    use sampled_points, only: sequence
    implicit none
    real, intent(in) :: lo,hi
    real, intent(inout) :: value
    integer, intent(in) :: level
    interface
        function map(x)
            real, intent(in) :: x(:)
            real :: map(size(x))
        end function
    end interface
    real :: samples(level+1)
    if(level == 1) then
        value=(hi-lo)*sum(map([lo,hi]))
    else if(level == 2) then
        samples=[lo,(lo+hi)*0.5,hi]
        value=value+2.0*sum(map(samples))
    else
        value=value+sum(map(sequence(lo,1.0,level)))
    end if
end subroutine

function double_points(x)
    implicit none
    real, intent(in) :: x(:)
    real :: double_points(size(x))
    double_points=2.0*x
end function

program check_sample
    use sample_api, only: estimate
    implicit none
    real :: lo,hi,value
    integer :: level
    interface
        function double_points(x)
            real, intent(in) :: x(:)
            real :: double_points(size(x))
        end function
    end interface
    lo=1.0
    hi=3.0
    do level=1,3
        call estimate(double_points,lo,hi,value,level)
        print '(f7.1)',value
    end do
end program
