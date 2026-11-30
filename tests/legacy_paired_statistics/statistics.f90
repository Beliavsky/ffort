program pair_test
    implicit none
    real(8) :: a(4), b(4), value
    a = [1d0,2d0,3d0,1d7]
    b = [2d0,8d0,4d0,1d7]
    call centered_product(3,a,b,value)
    if(abs(value-2d0)>1d-12) stop 1
    print *,value
    call centered_product(3,a,a,value)
    if(abs(value-2d0)>1d-12) stop 2
    print *,value
    if(any(a/=[1d0,2d0,3d0,1d7]).or.any(b/=[2d0,8d0,4d0,1d7])) stop 3
    value=-1d0
    call centered_product(0,a,b,value)
    if(value/=0d0) stop 4
    print *,value
end program

subroutine centered_product(n,a,b,value)
    implicit none
    integer :: n
    real(8) :: a(n)
    real(8) :: b(n)
    real(8) :: value
    real(8) :: da(n), db(n), ca, cb
    if (n<=0) then
        value=0d0
        return
    end if
    call average(n,a,ca)
    call average(n,b,cb)
    da=a-ca
    db=b-cb
    value=dot_product(da,db)
end subroutine

subroutine average(m,z,mu)
    implicit none
    integer :: m
    real(8) :: z(m)
    real(8) :: mu
    mu=sum(z(1:m))/real(m,kind=8)
end subroutine
