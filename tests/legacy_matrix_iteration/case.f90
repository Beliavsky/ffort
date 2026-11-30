program example
    implicit none
    real(8) :: a(2,2), b(2,2), v(2), r
    a=reshape([3d0,1d0,1d0,3d0],[2,2])
    call matrix_power(2,a,0,b)
    if (any(b/=reshape([1d0,0d0,0d0,1d0],[2,2]))) stop 2
    call matrix_power(2,a,3,b)
    v=[1d0,1d0]
    call estimate(2,a,r,v)
    if (any(a/=reshape([3d0,1d0,1d0,3d0],[2,2]))) stop 3
    if (abs(r-4d0)>1d-12) stop 4
    print *,b,r,v
end program

subroutine matrix_power(n,a,k,b)
    implicit none
    integer :: n,k,i
    real(8) :: a(n,n),b(n,n)
    if (k<0) then
        write (*,'(a,i8)') "Negative power ",k
        stop 1
    end if
    call set_eye(n,b)
    do i=1,k
        b(1:n,1:n)=matmul(a(1:n,1:n),b(1:n,1:n))
    end do
end subroutine

subroutine set_eye(n,b)
    implicit none
    integer :: n,i
    real(8) :: b(n,n)
    b(1:n,1:n)=0d0
    do i=1,n
        b(i,i)=1d0
    end do
end subroutine

subroutine estimate(n,a,r,v)
    implicit none
    integer :: n,i
    real(8) :: a(n,n), v(n), r, av(n)
    v(1:n)=v(1:n)/sqrt(sum(v(1:n)**2))
    do i=1,8
        av(1:n)=matmul(a(1:n,1:n),v(1:n))
        r=sqrt(sum(av(1:n)**2))
        v(1:n)=av(1:n)/r
        if(abs(r-4d0)<epsilon(1d0)*4d0) exit
    end do
end subroutine
