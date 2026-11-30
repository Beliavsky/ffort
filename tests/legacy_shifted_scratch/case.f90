program check_workspace
    implicit none
    real(8) :: x(3)
    x=[2d0,4d0,9d0]
    call prefix(3,x)
    call prefix(0,x)
    print *,int(x)
end program

subroutine prefix(n,x)
    implicit none
    integer :: n,i
    real(8) :: work(n+1)
    real(8) :: x(n)
    work(1)=0d0
    do i=1,n
        work(i+1)=work(i)+x(i)
    end do
    print *,int(work(n+1))
end subroutine
