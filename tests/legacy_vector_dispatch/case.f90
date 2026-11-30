subroutine choose_vector(problem,n,c)
    implicit none
    integer :: problem,n
    real(8) :: c(n)
    if (problem == 1) then
        call put_triplet(n,c)
    else if (problem == 2) then
        call put_first(n,c)
    else
        write (*,'(a,i0)') 'unknown vector: ',problem
        stop 1
    end if
end subroutine
subroutine put_triplet(n,c)
    implicit none
    integer :: n
    real(8) :: c(n)
    c(1:n)=[1d0,2d0,3d0]
end subroutine
subroutine put_first(n,c)
    implicit none
    integer :: n
    real(8) :: c(n)
    c(1)=7d0
    c(2:n)=0d0
end subroutine
program verify
    implicit none
    real(8) :: v(4)
    v=-99d0
    call choose_vector(1,3,v)
    print '(4f9.2)',v
    call choose_vector(2,2,v)
    print '(4f9.2)',v
end program
