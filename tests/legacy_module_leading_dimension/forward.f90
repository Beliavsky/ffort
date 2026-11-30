module kernels
    implicit none
contains
    subroutine relay(a,lda,m,n,pivot,work,status)
        integer :: lda,m,n,pivot(n),status
        real(8) :: a(lda,n), work(n)
        pivot(1:n)=0
        call child(a,lda,m,n,pivot,work)
        status=pivot(2)+int(a(1,2))
    end subroutine

    subroutine child(a,lda,m,n,pivot,work)
        integer, intent(in) :: lda,m,n
        integer, intent(inout) :: pivot(n)
        real(8), intent(inout) :: a(lda,n)
        real(8), intent(out) :: work(n)
        integer :: i,j
        work(1)=10d0
        do j=1,n
            pivot(j)=pivot(j)+j
            do i=1,m
                a(i,j)=a(i,j)+100d0
            end do
        end do
    end subroutine
end module
program p
    use kernels
    implicit none
    real(8) :: a(4,3),work(3)
    integer :: pivot(3),status
    a=reshape([1d0,2d0,-9d0,-9d0,5d0,6d0,-9d0,-9d0,9d0,10d0,-9d0,-9d0],[4,3])
    pivot=-1
    work=-2d0
    call relay(a,4,2,2,pivot,work,status)
    print *,int(a),pivot,int(work(1)),int(work(3)),status
end program
