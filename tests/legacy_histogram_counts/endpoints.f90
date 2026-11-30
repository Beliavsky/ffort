program endpoint_test
    implicit none
    integer :: counts(0:4)
    real(8) :: x(7)
    counts=-9
    x=[-1d0,0d0,1d0,2d0,3d0,4d0,5d0]
    call count_bins(7,x,0d0,4d0,2,counts)
    print *,counts
end program
subroutine count_bins(n,x,lo,hi,nb,counts)
    implicit none
    integer :: n,nb,i,k
    real(8) :: x(n),lo,hi,half_width
    integer :: counts(0:nb+1)
    counts(:)=0
    half_width=(hi-lo)/(2*nb)
    do i=1,n
        if(x(i)<lo)then
            k=0
        else if(x(i)>hi)then
            k=nb+1
        else
            k=nint(((hi-half_width-x(i))+(-half_width+x(i)-lo)*nb)/(hi-lo-2*half_width))
        end if
        counts(k)=counts(k)+1
    end do
end subroutine
