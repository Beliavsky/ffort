program witness
    use relay_api, only: relay
    implicit none
    interface
        function cdf(x)
            real, intent(in) :: x(:)
            real :: cdf(size(x))
        end function
    end interface
    real :: a(3)
    real :: empty(0)
    a = [-1.0, 0.0, 1.0]
    call relay(a, cdf)
    call relay(empty, cdf)
    if (any(a /= [-1.0, 0.0, 1.0])) error stop 1
end program
