program check_elimination
    implicit none
    real(8) :: a(2,3)
    integer :: info
    a=reshape([0d0,1d0,2d0,1d0,6d0,5d0],[2,3])
    call eliminate(2,1,a,info)
    print *,int(a(:,3)),info
    a=reshape([0d0,0d0,1d0,2d0,7d0,9d0],[2,3])
    call eliminate(2,1,a,info)
    print *,int(a(:,3)),info
end program
subroutine eliminate(n,nrhs,a,info)
    implicit none
    integer :: n,nrhs,info
    real(8) :: a(n,n+nrhs),t(n+nrhs)
    real(8) :: scale
    integer :: i,j,k,pivot
    info=0
    do k=1,n
        pivot=k
        do i=k+1,n
            if(abs(a(i,k))>abs(a(pivot,k))) pivot=i
        end do
        if(a(pivot,k)==0d0) then
            info=k
            return
        end if
        t(:)=a(k,:)
        a(k,:)=a(pivot,:)
        a(pivot,:)=t(:)
        a(k,:)=a(k,:)/a(k,k)
        do j=1,n
            if(j==k) cycle
            scale=a(j,k)
            a(j,:)=a(j,:)-scale*a(k,:)
        end do
    end do
end subroutine
