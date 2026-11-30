program example
    implicit none
    real(8) :: a(2,2), empty(0,0), coefficients(0:2), zero_order(0:0)
    a=reshape([2d0,3d0,1d0,4d0],[2,2])
    call polynomial(2,a,coefficients)
    call polynomial(0,empty,zero_order)
    if (any(coefficients/=[5d0,-6d0,1d0]).or.zero_order(0)/=1d0) stop 1
    if (any(a/=reshape([2d0,3d0,1d0,4d0],[2,2]))) stop 2
    print *, coefficients,zero_order
end program

subroutine polynomial(n,a,p)
    implicit none
    integer :: n,k,i
    real(8) :: a(n,n),p(0:n), w(n,n), aw(n,n), diagonal_sum, t
    call eye(n,w)
    p(n)=1d0
    do k=n-1,0,-1
        aw(1:n,1:n)=matmul(a(1:n,1:n),w(1:n,1:n))
        t=diagonal_sum(n,aw)
        p(k)=-t/real(n-k,kind=8)
        w(1:n,1:n)=aw(1:n,1:n)
        do i=1,n
            w(i,i)=w(i,i)+p(k)
        end do
    end do
end subroutine

subroutine eye(n,w)
    implicit none
    integer :: n,i
    real(8) :: w(n,n)
    w(1:n,1:n)=0d0
    do i=1,n
        w(i,i)=1d0
    end do
end subroutine

function diagonal_sum(n,a)
    implicit none
    integer :: n,i
    real(8) :: a(n,n),diagonal_sum
    diagonal_sum=0d0
    do i=1,n
        diagonal_sum=diagonal_sum+a(i,i)
    end do
end function
