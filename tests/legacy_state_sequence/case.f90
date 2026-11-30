program example
    implicit none
    real(8), external :: next_value
    integer :: seed, saved_seed, i
    real(8) :: x(2,3), z
    seed = 10
    x = -99d0
    z = next_value(seed)
    call fill_vector(5,seed,x)
    print *, z,seed,x
    seed = 20
    x = -88d0
    call fill_matrix(2,3,seed,x)
    print *, seed,x
    saved_seed = seed
    call fill_matrix(0,3,seed,x)
    if (seed/=saved_seed) stop 2
end program

function next_value(seed)
    implicit none
    integer :: seed
    real(8) :: next_value
    if (seed==0) then
        write (*,'(a)') "seed is zero"
        stop 1
    end if
    seed = seed+1
    next_value = real(seed,kind=8)
end function

subroutine fill_vector(n,seed,x)
    implicit none
    integer :: n, seed, i
    real(8) :: x(n)
    if (seed==0) then
        write (*,'(a)') "seed is zero"
        stop 1
    end if
    do i=1,n
        seed=seed+i
        x(i)=real(seed,kind=8)
    end do
end subroutine

subroutine fill_matrix(m,n,seed,a)
    implicit none
    integer :: m,n,seed
    real(8) :: a(m,n)
    call fill_vector(m*n,seed,a)
end subroutine
