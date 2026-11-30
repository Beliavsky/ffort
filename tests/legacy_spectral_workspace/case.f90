program example
    implicit none
    real(8), external :: norm2_matrix
    real(8) :: a(2,2), value
    a = reshape([1d0,0d0,1d0,1d0],[2,2])
    value = norm2_matrix(2,2,a)
    if (abs(value-(1d0+sqrt(5d0))/2d0)>1d-10) stop 1
    if (any(a /= reshape([1d0,0d0,1d0,1d0],[2,2]))) stop 2
    print *, value
end program

function norm2_matrix(m,n,a)
    implicit none
    integer :: m,n
    real(8) :: a(m,n), w(m,m), d(m), norm2_matrix
    w(1:m,1:m) = matmul(a(1:m,1:n), transpose(a(1:m,1:n)))
    call rotate2(m,w)
    call diagonal(m,w,d)
    norm2_matrix = sqrt(maxval(d(1:m)))
end function

subroutine rotate2(n,w)
    implicit none
    integer :: n,i
    real(8) :: w(n,n), norm_f, scale, t, u
    real(8), parameter :: tolerance=1d-12
    scale = norm_f(n,n,w)
    i = 0
    do
        if (abs(w(2,1)) <= tolerance*scale) exit
        if (i == 1) exit
        i = i+1
        t = 0.5d0*(w(1,1)+w(2,2))
        u = sqrt((0.5d0*(w(1,1)-w(2,2)))**2+w(1,2)**2)
        w(1,1) = t+u
        w(2,2) = t-u
        w(1,2) = 0d0
        w(2,1) = 0d0
    end do
end subroutine

subroutine diagonal(n,w,d)
    implicit none
    integer :: n,i
    real(8) :: w(n,n), d(n)
    do i=1,n
        d(i)=w(i,i)
    end do
end subroutine

function norm_f(m,n,a)
    implicit none
    integer :: m,n
    real(8) :: a(m,n), norm_f
    norm_f=sqrt(sum(a(1:m,1:n)**2))
end function
