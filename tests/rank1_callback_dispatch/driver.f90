program witness
    use relay_api, only: relay
    implicit none
    interface
        function plus_sum(x)
            real, intent(in), dimension(:) :: x
            real, dimension(size(x)) :: plus_sum
        end function
    end interface
    interface
        function minus_sum(x)
            real, intent(in), dimension(:) :: x
            real, dimension(size(x)) :: minus_sum
        end function
    end interface
    real :: a(3), b(2), z(0)
    a = [3., -1., 2.]
    b = [4., 1.]
    call relay(a,plus_sum)
    call relay(a,minus_sum)
    call relay(b,plus_sum)
    call relay(b,minus_sum)
    call relay(z,plus_sum)
    if (any(a /= [3.,-1.,2.]) .or. any(b /= [4.,1.])) error stop 9
end program
