program test_permutation
    implicit none
    integer :: p(6), state
    real(8) :: x(6)
    state=20
    x=[1d0,2d0,3d0,4d0,5d0,99d0]
    call shuffle(0,x,state)
    call shuffle(1,x,state)
    if(state/=20.or.any(x/=[1d0,2d0,3d0,4d0,5d0,99d0])) stop 1
    call shuffle(5,x,state)
    if(state/=24.or.x(6)/=99d0) stop 2
    print *,state,x
    p=[3,2,1,5,4,-71]
    call arrange(5,p,x)
    if(any(p/=[3,2,1,5,4,-71]).or.x(6)/=99d0) stop 3
    print *,p,x
end program

subroutine shuffle(n,x,state)
    implicit none
    integer :: n
    real(8) :: x(n)
    integer :: state
    integer :: order(n)
    call draw(n,state,order)
    call arrange(n,order,x)
end subroutine

subroutine draw(n,state,order)
    implicit none
    integer :: n
    integer :: state
    integer :: order(n)
    integer :: pick,i,k,t
    do i=1,n
        order(i)=i
    end do
    do i=1,n-1
        k=pick(i,n,state)
        t=order(k)
        order(k)=order(i)
        order(i)=t
    end do
end subroutine

integer function pick(lo,hi,state)
    implicit none
    integer :: lo,hi,state
    real(4) :: frac
    if(state==0) then
        write(*,'(a)') 'invalid initial state'
        stop 1
    end if
    state=state+1
    frac=real(max(state,lo),kind=4)/real(hi,kind=4)
    pick=min(hi,max(lo,nint(frac,kind=4)))
end function

integer function missing(n,order)
    implicit none
    integer :: n
    integer :: order(n)
    integer :: i,j
    missing=0
    do i=1,n
        missing=i
        do j=1,n
            if(order(j)/=i) cycle
            missing=0
            exit
        end do
        if(missing/=0) then
            write(*,'(a,i4)') 'missing index ',i
            exit
        end if
    end do
end function

subroutine arrange(n,order,x)
    implicit none
    integer :: n
    integer :: order(n)
    real(8) :: x(n),held
    integer :: missing,bad,i,j,k
    bad=missing(n,order)
    if(bad.ne.0) stop 1
    do i=1,n
        if(order(i)<0) cycle
        held=x(i)
        j=i
        do
            k=order(j)
            order(j)=-k
            if(k<1.or.k>n) then
                write(*,'(a,i8,a,i8)') 'segment ',j,' invalid target ',k
                stop 1
            end if
            if(k==i) exit
            x(j)=x(k)
            j=k
        end do
        x(j)=held
    end do
    order(1:n)=-order(1:n)
end subroutine
