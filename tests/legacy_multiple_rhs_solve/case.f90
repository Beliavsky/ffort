program demo
    implicit none
    real(8) :: a(2,2), b(2,3), answer(2,3)
    a = reshape([0d0,2d0,1d0,3d0],[2,2])
    b = reshape([2d0,8d0,4d0,16d0,6d0,24d0],[2,3])
    call solve_copy(2,3,a,b,answer)
    if (maxval(abs(matmul(a,answer)-b)) > 1d-12) stop 2
    print *, answer
end program

subroutine solve_core(n,factors,nb,sol,status)
    implicit none
    integer :: n,nb,status
    real(8) :: factors(n,n),sol(n,nb),row(nb)
    status = 0
    if (factors(2,1) == 0d0) then
        status = 1
        return
    end if
    row(1:nb) = sol(2,1:nb)
    sol(2,1:nb) = sol(1,1:nb)/factors(1,2)
    sol(1,1:nb) = (row(1:nb)-factors(2,2)*sol(2,1:nb))/factors(2,1)
    factors(1,1) = 1d0
end subroutine

subroutine solve_copy(n,nb,a,b,c)
    implicit none
    integer :: n,nb,flag
    real(8) :: a(n,n),b(n,nb),c(n,nb),scratch(n,n)
    scratch(1:n,1:n) = a(1:n,1:n)
    c(1:n,1:nb) = b(1:n,1:nb)
    call solve_core(n,scratch,nb,c,flag)
    if (flag /= 0) then
        write (*,'(a,i2)') "Singular matrix at step ", flag
        stop 1
    end if
end subroutine
