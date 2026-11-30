program witness
    implicit none
    real(8) :: a(-1:2,4:7)
    integer :: i,j,l,r
    do j=4,7
        do i=-1,2
            a(i,j)=100*j+i
        end do
    end do
    call edit(3,a(0,5),l,r)
    print *,l,r
    do j=4,7
        print *,int(a(:,j))
    end do
end program

subroutine edit(n,b,l,r)
    implicit none
    integer :: n,l,r
    integer, parameter :: leading=2
    real(8) :: b(leading,n)
    b(1,1)=b(1,1)+1000
    b(2,2)=b(2,2)+2000
    b(2,3)=b(2,3)+3000
    l=1
    r=n+1
end subroutine
