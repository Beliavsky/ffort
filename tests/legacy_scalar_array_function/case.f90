program check_bracket
    implicit none
    real(8) :: x(5)
    integer, external :: bracket
    x=[1d0,3d0,5d0,9d0,11d0]
    print *,bracket(5,x,-1d0),bracket(5,x,7d0),bracket(5,x,10d0)
end program
function bracket(n,x,value)
    implicit none
    integer :: n,bracket,first,last,mid
    real(8) :: x(n),value
    if(value<x(1).or.value>x(n))then
        bracket=-1
        return
    end if
    first=1; last=n
    do while(last-first>1)
        mid=(first+last)/2
        if(x(mid)>value)then
            last=mid
        else
            first=mid
        end if
    end do
    bracket=first
end function
