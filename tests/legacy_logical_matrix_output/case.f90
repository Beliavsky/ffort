program p
    implicit none
    integer :: m,n
    real(8) :: a(2,3)
    logical :: flag
    m=2
    n=3
    a=1.0d0
    call predicate(m,n,a,flag)
    print '(l1)',flag
    a(2,3)=-1.0d0
    call predicate(m,n,a,flag)
    print '(l1)',flag
end program
subroutine predicate(m,n,a,flag)
    implicit none
    integer :: m,n
    real(8) :: a(m,n)
    logical(4) :: flag
    flag=all(0.0d0<=a(1:m,1:n))
    return
end subroutine
