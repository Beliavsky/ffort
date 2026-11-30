program demo
    implicit none
    integer :: a(-2:2), p(4:8)
    a=[10,20,30,40,99]
    p=[2,1,4,3,88]
    call rotate(4,p,a)
    print *,a
    print *,p
    call rotate(0,p,a)
    print *,a(2),p(8)
end program

subroutine rotate(n,p,a)
    implicit none
    integer :: n
    integer :: p(n),a(n)
    integer :: valid,j,k,t
    if (valid(n,p)/=1) return
    do j=1,n
        k=p(j)
        if (k<=j) cycle
        t=a(j)
        a(j)=a(k)
        a(k)=t
    end do
    p(1:n)=-p(1:n)
    p(1:n)=-p(1:n)
end subroutine

integer function valid(n,p) result(ok)
    implicit none
    integer :: n
    integer :: p(n)
    integer :: j
    ok=0
    do j=1,n
        if (p(j)<1.or.p(j)>n) return
    end do
    ok=1
end function
