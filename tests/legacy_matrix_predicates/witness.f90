program demo
    implicit none
    logical, external :: small_delta
    logical, external :: in_range
    logical, external :: integer_valued
    real(kind=8) :: r(-1:1,0:1), s(3,2)
    r = 8.0d0
    s = 0.0d0
    s(3,2) = 0.1d0
    if (.not. small_delta(3,1,r,s)) error stop 1
    if (small_delta(3,2,r,s)) error stop 2
    if (.not. small_delta(0,2,r,s)) error stop 3
    r = 1.0d0
    r(1,1) = 1.5d0
    if (.not. in_range(3,1,r)) error stop 4
    if (in_range(3,2,r)) error stop 5
    if (.not. integer_valued(3,1,r)) error stop 6
    if (integer_valued(3,2,r)) error stop 7
    if (.not. in_range(0,2,r) .or. .not. integer_valued(0,2,r)) error stop 9
    if (r(1,1) /= 1.5d0 .or. s(3,2) /= 0.1d0) error stop 8
    print '(a)', 'matrix predicate passed'
end program

logical function small_delta(m,n,r,s) result(good)
    implicit none
    integer :: m,n,i,j
    real(kind=8) :: r(m,n), s(m,n), gap
    good = .true.
    do j = 1,n
        do i = 1,m
            gap = (r(i,j)+s(i,j)) - r(i,j)
            if (epsilon(r(i,j))*abs(r(i,j)) < abs(gap)) then
                good = .false.
                exit
            end if
        end do
    end do
end function

logical function in_range(m,n,r)
    implicit none
    integer :: m,n
    real(kind=8) :: r(m,n)
    in_range = .not. any(r(1:m,1:n) < 0.0d0 .or. 1.0d0 < r(1:m,1:n))
end function

logical function integer_valued(m,n,r)
    implicit none
    integer :: m,n
    real(kind=8) :: r(m,n)
    integer_valued = all(r(1:m,1:n) == aint(r(1:m,1:n)))
end function
