program check_counts
    implicit none
    integer :: counts(0:5)
    real(8) :: x(4)
    counts=-1
    x=[-1d0,0d0,2d0,5d0]
    call count_bins(4,x,0d0,3d0,3,counts)
    print *,counts
end program
subroutine count_bins(n,x,lo,hi,nb,counts)
    implicit none
    integer :: n,nb,i,k
    real(8) :: x(n),lo,hi
    integer :: counts(0:nb+1)
    counts(:)=0
    do i=1,n
        k=max(0,min(nb+1,1+floor((x(i)-lo)*nb/(hi-lo))))
        counts(k)=counts(k)+1
    end do
end subroutine
