program demo
    implicit none
    logical, external :: is_binary
    real(kind=8) :: x(-1:1,2:3)
    x = 1.0d0
    x(-1,2) = 0.0d0
    x(1,3) = 7.0d0
    if (.not. is_binary(3,1,x)) error stop 1
    if (is_binary(3,2,x)) error stop 2
    if (.not. is_binary(0,2,x)) error stop 3
    if (x(1,3) /= 7.0d0) error stop 4
    print '(a)', 'matrix predicate passed'
end program demo

function is_binary(m,n,x) result(ok)
    implicit none
    integer :: m,n
    real(kind=8) :: x(m,n)
    logical :: ok, good
    integer :: i,j
    good = .true.
    do j = 1,n
        do i = 1,m
            if (x(i,j) /= 0.0d0 .and. x(i,j) /= 1.0d0) then
                good = .false.
                exit
            end if
        end do
    end do
    ok = good
end function is_binary
