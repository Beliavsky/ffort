program test_bracket
    implicit none
    real(8) :: x(7)
    integer :: lo, hi, guess
    x = [0d0,2d0,4d0,6d0,8d0,10d0,12d0]

    guess=1
    call find_from(6,x,7d0,guess,lo,hi)
    if (any([guess,lo,hi]/=[1,4,5])) stop 11
    print *, guess,lo,hi

    guess=5
    call find_from(6,x,3d0,guess,lo,hi)
    if (any([guess,lo,hi]/=[5,2,3])) stop 12
    print *, guess,lo,hi

    guess=0
    call find_from(6,x,6d0,guess,lo,hi)
    if (any([guess,lo,hi]/=[3,4,5])) stop 13
    print *, guess,lo,hi
    if(any(x/=[0d0,2d0,4d0,6d0,8d0,10d0,12d0])) stop 14
end program

subroutine find_from(n,x,val,guess,lo,hi)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: val
    integer :: guess,lo,hi
    if(n<2) then
        write (*,'(a)') 'Too few data points.'
        stop 1
    end if
    if(guess<1.or.guess>=n) guess=(n+1)/2
    lo=1
    hi=n
    if(val>=x(guess)) then
        call locate(n+1-guess,x(guess),val,lo,hi)
        lo=lo+guess-1
        hi=hi+guess-1
    else
        call locate(guess,x(1),val,lo,hi)
    end if
end

subroutine locate(m,x,val,lo,hi)
    implicit none
    integer :: m
    real(8) :: x(m)
    real(8) :: val
    integer :: lo,hi,j
    lo=m-1
    hi=m
    do j=2,m-1
        if(val<x(j)) then
            lo=j-1
            hi=j
            return
        end if
    end do
end
