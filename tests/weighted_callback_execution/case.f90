module relay_api
interface

subroutine relay(point, callback, mode, draws, passes, verbose, estimate, sd, chi2)
    implicit none
    real, intent(in) :: point(:)
    integer, intent(in) :: mode, draws, passes, verbose
    real, intent(out) :: estimate, sd, chi2
    interface
        function callback(x, weight)
            real, intent(in) :: x(:)
            real, intent(in) :: weight
            real :: callback
        end function
    end interface
end subroutine
end interface
end module

program witness
    use relay_api, only: relay
    implicit none
    interface
        function score(x, weight)
            real, intent(in) :: x(:)
            real, intent(in) :: weight
            real :: score
        end function
    end interface
    real :: point(2), estimate, sd, chi2
    point=[2.0,5.0]
    call relay(point, score, 0, 18, 1, -1, estimate, sd, chi2)
    print '(3f8.2)', estimate, sd, chi2
    if (any(point/=[2.0,5.0])) error stop 1
end program

subroutine relay(point, callback, mode, draws, passes, verbose, estimate, sd, chi2)
    implicit none
    real, intent(in) :: point(:)
    integer, intent(in) :: mode, draws, passes, verbose
    real, intent(out) :: estimate, sd, chi2
    interface
        function callback(x, weight)
            real, intent(in) :: x(:)
            real, intent(in) :: weight
            real :: callback
        end function
    end interface
    real, save :: tmp(3), weight
    tmp(1) = point(1)
    tmp(2) = point(2)
    tmp(3) = 11.0
    weight = 0.5
    estimate = weight*callback(tmp(1:2),weight)
    sd = callback(tmp(1:3),weight)
    chi2 = callback(tmp(1:0),weight)
end subroutine

function score(x, weight)
    implicit none
    real, intent(in) :: x(:)
    real, intent(in) :: weight
    real :: score
    score = sum(x)+4.0*weight
end function
