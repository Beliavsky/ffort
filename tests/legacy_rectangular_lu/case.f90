program demo
    implicit none
    real(8) :: a(2,3), l(2,2), p(2,2), u(2,3)
    a = reshape([0d0,4d0,2d0,3d0,1d0,5d0],[2,3])
    l = -11d0
    p = -12d0
    u = -13d0
    call factor(2,3,a,l,p,u)
    print *, l, p, u
end program

subroutine set_identity(n,a)
    implicit none
    integer :: n,i
    real(8) :: a(n,n)
    a(1:n,1:n) = 0d0
    do i = 1,n
        a(i,i) = 1d0
    end do
end subroutine

subroutine factor(m,n,a,l,p,u)
    implicit none
    integer :: m,n,j,k
    real(8) :: a(m,n),l(m,m),p(m,m),u(m,n),t
    u(1:m,1:n) = a(1:m,1:n)
    call set_identity(m,l)
    p(1:m,1:m) = l(1:m,1:m)
    if (abs(u(2,1)) > abs(u(1,1))) then
        do k = 1,n
            t = u(1,k)
            u(1,k) = u(2,k)
            u(2,k) = t
        end do
        do k = 1,m
            t = p(1,k)
            p(1,k) = p(2,k)
            p(2,k) = t
        end do
    end if
    do j = 1,min(m-1,n)
        l(j+1,j) = u(j+1,j)/u(j,j)
        u(j+1,j) = 0d0
        u(j+1,j+1:n) = u(j+1,j+1:n)-l(j+1,j)*u(j,j+1:n)
    end do
end subroutine
