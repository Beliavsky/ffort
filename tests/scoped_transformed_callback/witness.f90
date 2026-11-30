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
    value=sum(transform([1.0,3.0]))
contains
    function transform(values)
        real, intent(in) :: values(:)
        real :: transform(size(values))
        transform=map(hi+values**2)/(1.0+values)
    end function
end subroutine

function direct_map(x)
    implicit none
    real, intent(in) :: x(:)
    real :: direct_map(size(x))
    direct_map=x
end function

function affine_map(x)
    implicit none
    real, intent(in) :: x(:)
    real :: affine_map(size(x))
    affine_map=2.0*x+8.0
end function

program check_live_map
    use sample_api, only: estimate
    implicit none
    real :: value
    interface
        function direct_map(x)
            real, intent(in) :: x(:)
            real :: direct_map(size(x))
        end function
    end interface
    interface
        function affine_map(x)
            real, intent(in) :: x(:)
            real :: affine_map(size(x))
        end function
    end interface
    value=0.0
    call estimate(direct_map,1.0,3.0,value,1)
    print '(f7.1)',value
    call estimate(affine_map,1.0,3.0,value,1)
    print '(f7.1)',value
    call estimate(affine_map,1.0,11.0,value,1)
    print '(f7.1)',value
    call estimate(direct_map,1.0,11.0,value,1)
    print '(f7.1)',value
    call estimate(direct_map,1.0,3.0,value,1)
    print '(f7.1)',value
end program
