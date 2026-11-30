program p
    implicit none
    real(8) :: a(-1:2,4:6)
    integer :: i,j
    do j=4,6
        do i=-1,2
            a(i,j)=100*j+i
        end do
    end do
    call exchange(2,a(0:1,4),a(0:1,6))
    do j=4,6
        print *,int(a(:,j))
    end do
end program

subroutine exchange(n,a,b)
    implicit none
    integer :: n
    real(8) :: a(n),b(n),tmp(n)
    tmp(1:n)=a(1:n)
    a(1:n)=b(1:n)
    b(1:n)=tmp(1:n)
end subroutine
