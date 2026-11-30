program demo
    implicit none
    real(8) :: a(4,3)
    a=reshape([1d0,2d0,-9d0,-8d0,4d0,5d0,-7d0,-6d0,7d0,8d0,-5d0,-4d0],[4,3])
    call report(4,2,3,a,'padded')
    call report(4,0,3,a,'empty')
    print *,int(a(4,3))
end program

subroutine report(lda,m,n,a,title)
    implicit none
    integer :: lda,m,n
    real(8) :: a(lda,n)
    character(*) :: title
    call show(lda,m,n,a,title)
end subroutine

subroutine show(lda,m,n,a,title)
    implicit none
    integer :: lda,m,n
    real(8) :: a(lda,n)
    character(*) :: title
    integer :: i,j
    print *,trim(title)
    do j=1,n
        do i=1,m
            print *,int(a(i,j))
        end do
    end do
end subroutine
