module m_rotate
    implicit none
    integer, parameter :: dp=kind(0d0)
contains
    subroutine rotate(n,lda,p,a,j,k)
        integer, intent(in) :: n,lda,p,j,k
        real(dp), intent(inout) :: a(lda,p)
        call drot(n,a(2,j),1,a(2,k),1,0d0,1d0)
    end subroutine
    subroutine drot(n,x,ix,y,iy,c,s)
        integer :: n,ix,iy,i
        real(dp) :: x(*)
        real(dp) :: y(*)
        real(dp) :: c,s,t
        do i=1,n
            t=c*x(1+(i-1)*ix)+s*y(1+(i-1)*iy)
            y(1+(i-1)*iy)=c*y(1+(i-1)*iy)-s*x(1+(i-1)*ix)
            x(1+(i-1)*ix)=t
        end do
    end subroutine

end module
program test_rotation
    use m_rotate
    implicit none
    real(dp) :: a(4,3),before(4,3)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0,7d0,8d0,9d0,10d0,11d0,12d0],[4,3])
    before=a
    call rotate(0,4,3,a,1,3)
    if(any(a/=before)) stop 1
    call rotate(2,4,3,a,1,3)
    if(any(a(:,1)/=[1d0,10d0,11d0,4d0])) stop 2
    if(any(a(:,2)/=before(:,2))) stop 3
    if(any(a(:,3)/=[9d0,-2d0,-3d0,12d0])) stop 4
    print *,a
end program
