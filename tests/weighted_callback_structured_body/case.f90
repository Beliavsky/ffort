module model_kind
    implicit none
    integer, parameter :: sp = 4
end module

module environment
    use model_kind
    implicit none
    real(sp) :: shift
end module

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
    use environment
    implicit none
    interface
        function score(x, weight)
            real, intent(in) :: x(:)
            real, intent(in) :: weight
            real :: score
        end function
    end interface
    real :: point(2), estimate, sd, chi2, input_shift
    integer :: i
    point=[2.0,5.0]
    do i=1,2
        read(*,*) input_shift
        shift = input_shift
        call relay(point, score, 0, 18, 1, -1, estimate, sd, chi2)
        print '(4f8.2)', estimate, sd, chi2, shift
    end do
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
    use model_kind
    use environment
    implicit none
    real(sp), intent(in) :: x(:)
    real(sp), intent(in) :: weight
    real(sp) :: score
    real :: distance
    distance = sum((x(:)-shift)*(x(:)-shift))
    if (distance < 20.0) then
        score = exp(-0.1*distance)
    else
        score = 0.0
    end if
    score = score * (2.0**size(x))
end function
