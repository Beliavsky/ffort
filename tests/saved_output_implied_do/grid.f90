module output_groups
    implicit none
contains
subroutine header(region, n)
    implicit none
    real, intent(in) :: region(:)
    integer, intent(in) :: n
    integer, save :: axis
    integer, save :: order(3)
    logical, save :: flags(3)

    order(:) = 1
    order(2:) = 7
    flags(:) = .false.
    flags(:2) = .true.

    write (*,100) (axis, region(axis), axis, region(axis+n), axis=1,n)
    write (*,'(3i4,3l3)') order, flags
100 format (2(i3,f7.2),/2(i3,f7.2))
end subroutine
end module

program demo
    use output_groups, only : header
    implicit none
    call header([-1.5, -2.5, 3.0, 4.5], 2)
    call header([-1.0, 2.0], 1)
end program
