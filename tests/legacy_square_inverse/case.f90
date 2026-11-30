program test_square_inverse
    implicit none
    real(8) :: a(2,2), b(2,2), c(2,2), d
    a=reshape([4d0,2d0,7d0,6d0],[2,2])
    b=99d0
    call inverse(a,b,d)
    c=matmul(a,b)
    print *, d,b,c,a
    a=reshape([2d0,4d0,1d0,2d0],[2,2])
    b=17d0
    call inverse(a,b,d)
    print *,d,b
end program

subroutine inverse(a,b,d)
    implicit none
    real(8) :: a(2,2),b(2,2),d,signed_area
    d=signed_area(a)
    if(d/=0d0) then
        b(1,1)=a(2,2)/d
        b(2,2)=a(1,1)/d
        b(1,2)=-a(1,2)/d
        b(2,1)=-a(2,1)/d
    else
        b(1:2,1:2)=0d0
    end if
end subroutine

real(8) function signed_area(a)
    implicit none
    real(8) :: a(2,2)
    signed_area=a(1,1)*a(2,2)-a(1,2)*a(2,1)
end function
