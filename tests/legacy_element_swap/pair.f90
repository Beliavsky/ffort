program t
    implicit none
    integer :: done
    real(8) :: a(6)
    a=[10d0,20d0,30d0,40d0,50d0,99d0]
    call pivot_step(5,a,3d0,done)
    if(done/=1.or.any(a/=[10d0,50d0,30d0,40d0,20d0,99d0])) stop 1
    print *,done,a
end program

subroutine pivot_step(n,a,p,done)
    implicit none
    integer :: n,done
    real(8) :: a(n)
    real(8) :: p
    integer :: left,right
    left=2
    right=n+1
    done=0
    if(p>0d0) then
        call swap(a(left),a(right-1))
        done=1
    end if
end subroutine

subroutine swap(x,y)
    implicit none
    real(8) :: x,y,temp
    temp=x
    x=y
    y=temp
end subroutine
