module quotient_api
    implicit none
    interface
        function safe_quotient(a, b, status)
            real, intent(in) :: a, b
            integer, intent(out) :: status
            real :: safe_quotient
        end function
    end interface
end module
function safe_quotient(a,b,status)
    implicit none
    real, intent(in) :: a,b
    integer, intent(out) :: status
    real :: safe_quotient
    if (b == 0.) then
        status = 1
        safe_quotient = 0.
    else
        status = 0
        safe_quotient = a/b
    end if
end function
program verify_quotient
    use quotient_api, only: safe_quotient
    implicit none
    real :: result
    integer :: flag
    flag = -9
    result = safe_quotient(8., 2., flag)
    print '(f7.2,i4)', result, flag
    result = safe_quotient(8., 0., flag)
    print '(f7.2,i4)', result, flag
end program
