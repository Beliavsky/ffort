program example
    implicit none
    real(8) :: a(2,3), bas(3,1), det
    integer :: dim
    a=reshape([2d0,0d0,0d0,4d0,2d0,8d0],[2,3])
    call basis(2,3,a,1,bas)
    call count_null(2,3,a,dim)
    if (dim/=1.or.maxval(abs(matmul(a,bas)))>1d-12) stop 1
    call reduce(2,3,a,det)
    print *, a, bas, det, dim
end program

subroutine basis(m,n,a,k,v)
    implicit none
    integer :: m,n,k,j
    real(8) :: a(m,n),v(n,k),w(m,n),det
    integer :: labels(n)
    w(1:m,1:n) = a(1:m,1:n)
    call reduce(m,n,w,det)
    labels(1:n) = 0
    do j=1,m
        labels(j)=j
    end do
    v(1:n,1:k)=0d0
    do j=1,m
        v(labels(j),1)=-w(j,n)
    end do
    v(n,1)=1d0
end subroutine

subroutine count_null(m,n,a,k)
    implicit none
    integer :: m,n,k
    real(8) :: a(m,n),w(m,n),det
    w(1:m,1:n) = a(1:m,1:n)
    call reduce(m,n,w,det)
    k=n-m
end subroutine

subroutine reduce(m,n,w,det)
    implicit none
    integer :: m,n,i,j
    real(8) :: w(m,n),det,pivot,machine_eps,tol
    tol=machine_eps()*sum(abs(w(1:m,1:n)))
    det=1d0
    do i=1,m
        if (abs(w(i,i))<=tol) exit
        pivot=w(i,i)
        det=det*pivot
        w(i,1:n)=w(i,1:n)/pivot
        do j=1,m
            if (j/=i) w(j,1:n)=w(j,1:n)-w(j,i)*w(i,1:n)
        end do
    end do
end subroutine

function machine_eps()
    implicit none
    real(8) :: machine_eps
    machine_eps = epsilon(1d0)
end function
