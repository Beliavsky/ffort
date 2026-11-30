module api
    implicit none
    interface
        function distance(value)
            real, intent(in) :: value
            real :: distance
        end function
    end interface
end module

program runner
    implicit none
    call probe(2.0)
end program

subroutine probe(x)
    use api, only: distance
    implicit none
    real, intent(in) :: x
    real :: value
    value = distance(2.0*x)
    print '(f8.2)', value
end subroutine

function distance(value)
    implicit none
    real, intent(in) :: value
    real :: distance
    distance = value**2 + 1.0
end function
