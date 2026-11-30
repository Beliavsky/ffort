module scalar_interfaces
    implicit none
    interface compute
        function compute_r4(x,y)
            real(4), intent(in) :: x,y
            real(4) :: compute_r4
        end function
        function compute_r8(x,y)
            real(8), intent(in) :: x,y
            real(8) :: compute_r8
        end function
        function compute_i(x)
            integer, intent(in) :: x
            integer :: compute_i
        end function
        function subtract_i(x,y)
            integer, intent(in) :: x,y
            integer :: subtract_i
        end function
    end interface
end module

program example
    use scalar_interfaces, only: compute
    implicit none
    real(4) :: a
    real(8) :: b
    integer :: k
    a = compute(10.0, y=2.0)
    b = compute(y=4.0_8, x=18.0_8)
    k = compute(5)
    if (a /= 8.0) error stop 1
    if (b /= 22.0_8) error stop 2
    if (k /= 25) error stop 3
    if (compute(compute(3),2) /= 7) error stop 4
    call use_generic(k)
    if (k /= 25) error stop 5
    print *, k
end program

function compute_r4(x,y)
    implicit none
    real(4), intent(in) :: x,y
    real(4) :: compute_r4
    real(4) :: delta
    delta = x-y
    if (delta >= 0.0) then
        compute_r4 = delta
    else
        compute_r4 = -delta
    end if
end function

function compute_r8(x,y)
    implicit none
    real(8), intent(in) :: x,y
    real(8) :: compute_r8
    compute_r8 = x+y
end function

function compute_i(x)
    implicit none
    integer, intent(in) :: x
    integer :: compute_i
    compute_i = x*x
end function

! This two-argument specific exercises an integer result from a nested call.
function subtract_i(x,y)
    implicit none
    integer, intent(in) :: x,y
    integer :: subtract_i
    subtract_i = x-y
end function

subroutine use_generic(answer)
    use scalar_interfaces, only: compute
    implicit none
    integer, intent(out) :: answer
    answer = compute(x=5)
end subroutine
