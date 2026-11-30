program t
    implicit none
    real(8) :: a(5),z(5)
    a=[3d0,4d0,6d0,7d0,99d0]
    z=-77d0
    call center(4,a,z)
    if(any(a/=[3d0,4d0,6d0,7d0,99d0]).or.z(5)/=-77d0) stop 1
    if(abs(sum(z(1:4)))>1d-14) stop 2
    print *,a,z
    a(1:4)=5d0
    call center(4,a,z)
    if(any(z(1:4)/=0d0).or.z(5)/=-77d0) stop 3
    print *,z
end program

subroutine center(n,a,z)
    implicit none
    integer :: n
    real(8) :: a(n),z(n)
    real(8) :: mu,ss
    call avg(n,a,mu)
    call power(n,a,ss)
    if(ss/=mu**2) then
        z(1:n)=(a(1:n)-mu)/sqrt(ss-mu**2)
    else
        z(1:n)=0d0
    end if
end subroutine

subroutine avg(n,x,mu)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: mu
    mu=sum(x(1:n))/real(n,kind=8)
end subroutine

subroutine power(n,x,ss)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: ss
    ss=sum(x(1:n)**2)/real(n,kind=8)
end subroutine
