program check_histogram_bounds
    implicit none
    integer :: bin(0:4)
    real(8) :: limits(0:3),data(4)
    data=[-1d0,0d0,2d0,5d0]
    call histogram(4,data,3,0d0,3d0,bin,limits)
    print *,bin,int(limits)
end program
subroutine histogram(n,x,nb,lo,hi,bin,limits)
    implicit none
    integer :: n,nb,i,k
    integer :: bin(0:nb+1)
    real(8) :: limits(0:nb),x(n),lo,hi
    bin(:)=0
    do i=1,n
        k=max(0,min(nb+1,1+floor((x(i)-lo)*nb/(hi-lo))))
        bin(k)=bin(k)+1
    end do
    do i=0,nb
        limits(i)=lo+(hi-lo)*i/nb
    end do
end subroutine
