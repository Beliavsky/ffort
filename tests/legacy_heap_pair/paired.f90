program test_paired
    implicit none
    integer :: state, i, j, cmp, step
    real(8) :: x(5), y(5)
    x=[4d0,1d0,2d0,3d0,99d0]
    y=[100d0,101d0,102d0,103d0,199d0]
    call order_pair(4,x,y,1,3,cmp)
    if(cmp/=1) stop 5
    call order_pair(4,x,x,2,2,cmp)
    if(cmp/=0) stop 6
    call parallel_order(0,x,y)
    call parallel_order(1,x,y)
    if(any(x/=[4d0,1d0,2d0,3d0,99d0])) stop 1
    call parallel_order(4,x,y)
    if(any(x/=[1d0,2d0,3d0,4d0,99d0])) stop 2
    if(any(y/=[101d0,102d0,103d0,100d0,199d0])) stop 3
    print *,x
    print *,y
    state=0
    cmp=0
    do step=1,5
        call exchange_request(2,state,i,j,cmp)
        print *,state,i,j
        if(state==0) exit
        cmp=1
    end do
    if(state/=0.or.step/=5) stop 4
end program

subroutine parallel_order(n,x,y)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: y(n)
    integer :: state, i, j, cmp
    if(n<=1) return
    state=0
    cmp=0
    i=0
    j=0
    do
        call exchange_request(n,state,i,j,cmp)
        if(state==0) exit
        if(state<0) then
            call order_pair(n,x,y,i,j,cmp)
        else
            call exchange_cells(x(i),x(j))
            call exchange_cells(y(i),y(j))
        end if
    end do
end subroutine

subroutine exchange_request(n,state,i,j,cmp)
    implicit none
    integer :: n,state,i,j,cmp
    integer,save :: next_index=0, pass=0
    if(state==0) then
        next_index=0
        pass=1
    else if(state==-1) then
        if(cmp>0) then
            i=next_index
            j=i+1
            state=1
            return
        end if
    end if
    next_index=next_index+1
    if(next_index>=n) then
        if(pass>=n) then
            state=0
            i=0
            j=0
            return
        end if
        pass=pass+1
        next_index=1
    end if
    i=next_index
    j=i+1
    state=-1
end subroutine


subroutine exchange_cells(x,y)
    implicit none
    real(8) :: x,y,t
    t=x
    x=y
    y=t
end subroutine

subroutine order_pair(n,x,y,i,j,cmp)
    implicit none
    integer :: n,i,j,cmp
    real(8) :: x(n),y(n)
    cmp=0
    if(x(i)<x(j)) then
        cmp=-1
    else if(x(j)<x(i)) then
        cmp=1
    else if(y(i)<y(j)) then
        cmp=-1
    else if(y(j)<y(i)) then
        cmp=1
    end if
end subroutine
