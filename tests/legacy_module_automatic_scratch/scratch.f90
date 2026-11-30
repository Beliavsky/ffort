module scratch
    implicit none
contains
    subroutine work(a,m,n,answer)
        integer :: m,n
        real(8) :: a(m,n)
        integer :: answer
        real(8) :: copy(m,n), buf(max(m+1,n)), cube(1,2,max(m,n))
        integer :: i,j
        answer=0
        do j=1,n
            do i=1,m
                copy(i,j)=2*a(i,j)
                answer=answer+int(copy(i,j))
            end do
        end do
        buf(max(m+1,n))=2d0
        cube(1,2,max(m,n))=3d0
        answer=answer+int(buf(max(m+1,n)))+int(cube(1,2,max(m,n)))
    end subroutine
end module
program p
    use scratch
    implicit none
    real(8) :: a(2,3)
    integer :: answer
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
    call work(a,2,3,answer)
    print *,answer
    call work(a,1,4,answer)
    print *,answer
end program
