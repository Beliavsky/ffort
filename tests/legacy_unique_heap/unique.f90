program test_unique
    implicit none
    real(8) :: x(6)
    integer :: reps(6), groups(6)
    x=[3d0,1d0,1.04d0,2d0,3.01d0,99d0]
    reps=-77
    groups=-88
    call group_values(5,x,3,0.05d0,reps,groups)
    if(any(x/=[3d0,1d0,1.04d0,2d0,3.01d0,99d0])) stop 1
    if(any(reps/=[2,4,1,-77,-77,-77])) stop 2
    if(any(groups/=[3,1,1,2,3,-88])) stop 3
    print *,reps,groups
end program

subroutine group_values(n,x,m,t,reps,groups)
    implicit none
    integer :: n,m
    real(8) :: x(n)
    real(8) :: t
    integer :: reps(m)
    integer :: groups(n)
    integer :: work(n)
    integer :: i,g
    call sort_indices(n,x,work)
    g=1
    reps(g)=work(1)
    groups(work(1))=g
    do i=2,n
        if(abs(x(work(i))-x(reps(g)))>t) then
            g=g+1
            reps(g)=work(i)
        end if
        groups(work(i))=g
    end do
end subroutine

subroutine sort_indices(n,x,p)
    implicit none
    integer :: n
    real(8) :: x(n)
    integer :: p(n)
    integer :: i,j,held
    do i=1,n
        p(i)=i
    end do
    do i=2,n
        j=i
        held=p(j)
        do while(j>1)
            if(x(p(j-1))<=x(held)) exit
            p(j)=p(j-1)
            j=j-1
        end do
        p(j)=held
    end do
end subroutine
