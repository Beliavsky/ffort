program test
    implicit none
    real(8) :: x(3), result(3)
    x = 0d0
    result = -9d0
    call normalize(2, x, result)
    if (any(result /= [1d0,0d0,-9d0])) stop 11

    x = [3d0,4d0,0d0]
    call normalize(3, x, result)
    if (any(abs(result - [0.6d0,0.8d0,0d0])>1d-13)) stop 12
    if (any(x /= [3d0,4d0,0d0])) stop 13
    print *, result
end program

subroutine normalize(n, x, result)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: result(n)
    real(8) :: length
    integer :: j
    real(8) :: magnitude

    if (n < 2) then
        write (*,'(a)') 'Need at least two coordinates.'
        stop 1
    end if
    length = magnitude(n, x)
    if (length == 0d0 .or. n < 1) then
        result(1:n) = 0d0
        result(1) = 1d0
        return
    end if
    do j=1,n
        result(j) = x(j)/length
    end do
end subroutine

function magnitude(n, a)
    implicit none
    integer :: n
    real(8) :: a(n)
    real(8) :: magnitude
    magnitude = sqrt(sum(a(1:n)*a(1:n)))
end function
