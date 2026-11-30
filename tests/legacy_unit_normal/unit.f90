program test_unit
    implicit none
    real(8) :: x(5)
    integer :: seed
    x=-91d0
    seed=10
    call unit(0,seed,x)
    if(seed/=10.or.any(x/=-91d0)) stop 3
    call unit(1,seed,x)
    if(seed/=11.or.x(1)/=-1d0.or.any(x(2:)/=-91d0)) stop 1
    print *,seed,x
    seed=10
    call unit(4,seed,x)
    if(seed/=14.or.abs(sum(x(1:4)**2)-1d0)>1d-13.or.x(5)/=-91d0) stop 2
    print *,seed,x
end program

subroutine unit(n,seed,x)
    implicit none
    integer :: n
    integer :: seed
    real(8) :: x(n)
    real(8) :: norm
    call transformed(n,seed,x)
    norm=sqrt(sum(x(1:n)**2))
    x(1:n)=x(1:n)/norm
end subroutine

subroutine transformed(n,seed,x)
    implicit none
    integer :: n
    integer :: seed
    real(8) :: x(n)
    real(8) :: work(n+1)
    real(8) :: step
    if(n==1) then
        work(1)=step(seed)
        x(1)=log(work(1))
    else
        call steps(n,seed,work)
        x(1:n:2)=log(work(1:n:2))
        x(2:n:2)=cos(work(2:n:2))
    end if
end

subroutine steps(n,seed,x)
    implicit none
    integer :: n
    integer :: seed
    real(8) :: x(n)
    integer :: i
    do i=1,n
        seed=seed+1
        x(i)=0.01d0*real(seed,kind=8)
    end do
end

function step(seed)
    implicit none
    integer :: seed
    real(8) :: step
    seed=seed+1
    step=0.01d0*real(seed,kind=8)
end
