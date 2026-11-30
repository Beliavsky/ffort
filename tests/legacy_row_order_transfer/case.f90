program check_transfer
    implicit none
    real(8) :: input(7),a(2,3),ref(2,3)
    input=[1d0,2d0,3d0,4d0,5d0,6d0,99d0]
    call from_rows(2,3,input,a)
    ref=reshape([1d0,4d0,2d0,5d0,3d0,6d0],[2,3])
    if(any(a/=ref).or.input(7)/=99d0) error stop 1
    print *,int(a),int(input(7))
end program
subroutine from_rows(m,n,rows,a)
    implicit none
    integer :: m,n,i,j,k
    real(8) :: a(m,n),rows(m*n)
    k=0
    do i=1,m
        do j=1,n
            k=k+1
            a(i,j)=rows(k)
        end do
    end do
end subroutine
