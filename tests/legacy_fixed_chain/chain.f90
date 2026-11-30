program test_chain
    implicit none
    real(8) :: a(4), b(4), c(4), w(4)
    a=[1d0,2d0,3d0,97d0]
    b=[4d0,5d0,6d0,98d0]
    c=[7d0,8d0,9d0,99d0]
    w=-77d0
    call compose(a,b,c,w)
    if(any(w/=[41d0,89d0,112d0,-77d0])) stop 1
    print *,a,b,c,w
end program

subroutine compose(a,b,c,w)
    implicit none
    real(8) :: a(3), b(3), c(3), w(3), q(3)
    call combine(b,c,q)
    call combine(a,q,w)
end subroutine

subroutine combine(a,b,w)
    implicit none
    real(8) :: a(3), b(3), w(3)
    w(1)=a(1)*b(2)+a(2)
    w(2)=a(2)*b(3)-a(3)
    w(3)=a(3)*b(1)+a(1)
end subroutine
