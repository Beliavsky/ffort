program test_selection
    implicit none
    real(8) :: a(7), r
    a=[4d0,7d0,1d0,5d0,3d0,8d0,99d0]
    r=-88d0
    call middle(6,a,r)
    if(r/=4d0.or.any(a/=[1d0,3d0,4d0,5d0,7d0,8d0,99d0])) stop 2
    print *,r,a
    a=[4d0,7d0,1d0,5d0,3d0,8d0,99d0]
    call middle(1,a,r)
    if(r/=4d0.or.any(a/=[4d0,7d0,1d0,5d0,3d0,8d0,99d0])) stop 3
    print *,r,a
    call pick(6,a,2,r)
    if(r/=3d0.or.any(a/=[1d0,3d0,4d0,5d0,7d0,8d0,99d0])) stop 4
    print *,r,a
end program

subroutine middle(n,a,result)
    implicit none
    integer :: n
    real(8) :: a(n)
    real(8) :: result
    integer :: place
    place=(n+1)/2
    call pick(n,a,place,result)
end

subroutine pick(n,a,k,result)
    implicit none
    integer :: n
    real(8) :: a(n)
    integer :: k
    real(8) :: result
    integer :: i,j,best
    real(8) :: temp
    if(k<1) then
        print '(a,i8)', 'Invalid rank: ',k
        stop 1
    end if
    if(n<k) then
        print '(a,i8)', 'Rank exceeds extent: ',k
        stop 1
    end if
    do i=1,k
        best=i
        do j=i+1,n
            if(a(j)<a(best)) best=j
        end do
        if(best/=i) then
            temp=a(i)
            a(i)=a(best)
            a(best)=temp
        end if
    end do
    result=a(k)
end
