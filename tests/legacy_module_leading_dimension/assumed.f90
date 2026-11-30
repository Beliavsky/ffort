module qr_shape
    implicit none
contains
    subroutine update_panel(a,lda,m,n,pivot)
        integer :: lda,m,n,i,j
        real(8) :: a(lda,*)
        integer :: pivot(n)
        do j=1,n
            pivot(j)=j
            do i=1,m
                a(i,j)=a(i,j)+100d0
            end do
        end do
    end subroutine
end module
program p
    use qr_shape
    implicit none
    real(8) :: a(4,3)
    integer :: pivot(3)
    a=reshape([1d0,2d0,-9d0,-9d0,5d0,6d0,-9d0,-9d0,9d0,10d0,-9d0,-9d0],[4,3])
    pivot=-1
    call update_panel(a,4,2,2,pivot)
    print *,int(a),pivot
end program
