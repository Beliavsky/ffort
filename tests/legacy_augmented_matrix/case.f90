program check_augmented
    implicit none
    real(8) :: a(2,3)
    integer :: info
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
    call swap_rows(2,1,a,info)
    print *,int(a),info
end program
subroutine swap_rows(n,nrhs,a,info)
    implicit none
    integer :: n,nrhs,info
    real(8) :: a(n,n+nrhs),t(n+nrhs)
    t(1:n+nrhs)=a(1,1:n+nrhs)
    a(1,1:n+nrhs)=a(2,1:n+nrhs)
    a(2,1:n+nrhs)=t(1:n+nrhs)
    info=0
end subroutine
