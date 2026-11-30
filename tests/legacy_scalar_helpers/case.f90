function sign_for_slot(i)
    implicit none
    integer :: i
    real(8) :: sign_for_slot
    sign_for_slot = 1d0
    if (mod(i,2) /= 0) sign_for_slot = -1d0
end function

function twice(z)
    implicit none
    real(8) :: z
    real(8) :: twice
    twice = 2d0*z
end function

function weight(n,i)
    implicit none
    integer :: n,i
    real(8) :: weight,twice,temp
    temp = real(n+i,kind=8)
    weight = twice(temp)
end function

subroutine fill_vector(n,x)
    implicit none
    integer :: n, i
    real(8) :: x(n)
    real(8) :: sign_for_slot,weight
    do i = 1, n
        x(i) = sign_for_slot(i+1)*weight(n,i)
    end do
end subroutine

program verify
    implicit none
    real(8) :: x(5)
    x = -99d0
    call fill_vector(3,x)
    write (*,'(5f6.1)') x
    call fill_vector(0,x)
    write (*,'(5f6.1)') x
end program
