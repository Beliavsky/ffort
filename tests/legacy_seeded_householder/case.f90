program example
    implicit none
    integer :: seed
    real(8) :: q(3,3), eye(3,3)
    seed = 10
    eye = reshape([1d0,0d0,0d0,0d0,1d0,0d0,0d0,0d0,1d0],[3,3])
    call generate(3,seed,q)
    if (seed/=16.or.maxval(abs(matmul(q,transpose(q))-eye))>1d-10) stop 1
    print *, seed,q
end program

subroutine generate(n,seed,q)
    implicit none
    integer :: n,seed,i,j
    real(8) :: q(n,n), col(n), v(n), normal_value
    do i=1,n
        do j=1,n
            if (i==j) then
                q(i,j)=1d0
            else
                q(i,j)=0d0
            end if
        end do
    end do
    j=1
    do i=1,n
        col(i)=normal_value(seed)
    end do
    call make_vector(n,col,j,v)
    call postmultiply(n,(q),v,q)
end subroutine

subroutine make_vector(n,x,k,v)
    implicit none
    integer :: n,k
    real(8) :: x(n),v(n),r
    v(1:n)=0d0
    if (k<1.or.k>=n) return
    r=sqrt(dot_product(x(k:n),x(k:n)))
    if (r==0d0) return
    v(k)=x(k)+sign(r,x(k))
    v(k+1:n)=x(k+1:n)
    r=sqrt(dot_product(v(k:n),v(k:n)))
    v(k:n)=v(k:n)/r
end subroutine

subroutine postmultiply(n,a,v,q)
    implicit none
    integer :: n,i,j,k
    real(8) :: a(n,n),v(n),q(n,n), t(n,n)
    do j=1,n
        do i=1,n
            t(i,j)=a(i,j)
            do k=1,n
                t(i,j)=t(i,j)-2d0*a(i,k)*v(k)*v(j)
            end do
        end do
    end do
    q(1:n,1:n)=t(1:n,1:n)
end subroutine

function normal_value(seed)
    implicit none
    integer :: seed
    real(8) :: normal_value, next_uniform, x,y
    x=next_uniform(seed)
    y=next_uniform(seed)
    normal_value=sqrt(-2d0*log(x))*cos(6.28d0*y)
end function

function next_uniform(seed)
    implicit none
    integer :: seed
    real(8) :: next_uniform
    seed=seed+1
    next_uniform=real(seed,kind=8)/100d0
end function
