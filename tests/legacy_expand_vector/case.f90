program check_expansion
    implicit none
    real(8) :: x(3), output(8)
    x=[0d0,6d0,12d0]
    output=-99d0
    call densify(3,x,2,output)
    print *,int(output)
end program
subroutine densify(n,x,fat,y)
    implicit none
    integer :: n,fat,i,j,k
    real(8) :: x(n),y((n-1)*(fat+1)+1)
    k=0
    do i=1,n-1
        do j=0,fat
            k=k+1
            y(k)=x(i)+(x(i+1)-x(i))*j/(fat+1)
        end do
    end do
    y(k+1)=x(n)
end subroutine
