! Authored control for a direct recursive assumed-shape REAL OUT section.
module recursive_fixture
    implicit none
    interface
        recursive subroutine spread(left,mid,right,seed,value)
            implicit none
            real, intent(in) :: left(:),mid(:),right(:),seed(:)
            real, intent(out) :: value(:)
        end subroutine
    end interface
end module

recursive subroutine spread(left,mid,right,seed,value)
    implicit none
    real, intent(in) :: left(:),mid(:),right(:),seed(:)
    real, intent(out) :: value(:)
    integer :: n,j
    real :: ll(size(mid)/2),dd(size(mid)/2),rr(size(mid)/2),ss(size(mid)/2)
    n=size(mid)
    if(n<=1)then
        value=seed
    else
        ll=left(2:n:2)
        dd=mid(2:n:2)
        rr=right(2:n:2)
        ss=seed(2:n:2)
        call spread(ll,dd,rr,ss,value(2:n:2))
        do j=1,n,2
            value(j)=seed(j)+left(j)+mid(j)+right(j)
        end do
    end if
end subroutine

program strided_recursion
    use recursive_fixture, only: spread
    implicit none
    real :: left(9),mid(9),right(9),seed(9),value(9)
    left=1.0
    mid=2.0
    right=3.0
    seed=[1.0,2.0,3.0,4.0,5.0,6.0,7.0,8.0,9.0]
    call spread(left,mid,right,seed,value)
    print '(9f6.1)',value
end program
