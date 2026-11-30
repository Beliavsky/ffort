program example
    implicit none
    real(8) :: x(3,2), a(3,2), b(3,2)
    x=reshape([1d0,5d0,9d0,2d0,2d0,2d0],[3,2])
    call normalize(3,2,x,a)
    call rescale(3,2,x,2d0,10d0,b)
    if (any(x/=reshape([1d0,5d0,9d0,2d0,2d0,2d0],[3,2]))) stop 1
    print *,a,b
end program

subroutine normalize(m,n,x,y)
    implicit none
    integer :: m,n,j
    real(8) :: x(m,n),y(m,n),lo(n),hi(n)
    call min_columns(m,n,x,lo)
    call max_columns(m,n,x,hi)
    do j=1,n
        if (lo(j)<hi(j)) then
            y(1:m,j)=(x(1:m,j)-lo(j))/(hi(j)-lo(j))
        else
            y(1:m,j)=0.5d0
        end if
    end do
end subroutine

subroutine rescale(m,n,x,a,b,y)
    implicit none
    integer :: m,n,j
    real(8) :: x(m,n),a,b,y(m,n),lo(n),hi(n)
    call min_columns(m,n,x,lo)
    call max_columns(m,n,x,hi)
    do j=1,n
        if (lo(j)<hi(j)) then
            y(1:m,j)=a+(b-a)*(x(1:m,j)-lo(j))/(hi(j)-lo(j))
        else
            y(1:m,j)=0.5d0*(a+b)
        end if
    end do
end subroutine

subroutine min_columns(m,n,x,z)
    implicit none
    integer :: m,n,j
    real(8) :: x(m,n),z(n)
    do j=1,n
        z(j)=minval(x(1:m,j))
    end do
end subroutine

subroutine max_columns(m,n,x,z)
    implicit none
    integer :: m,n,j
    real(8) :: x(m,n),z(n)
    do j=1,n
        z(j)=maxval(x(1:m,j))
    end do
end subroutine
