module store
    implicit none
    private
    public :: dp, n, order
    integer, parameter :: dp = selected_real_kind(12,60)
    integer :: n = 10
    integer, allocatable :: order(:)
    integer :: secret = 42
end module

module readers
    implicit none
    integer :: n = 99
contains
    subroutine read_from_module(x)
        use, non_intrinsic :: store, only: dp, n, order
        implicit none
        real(dp), intent(out) :: x
        x = real(n + order(2), dp)
    end subroutine

    subroutine read_from_host(x)
        implicit none
        integer, intent(out) :: x
        x = n
    end subroutine
end module

program demo
    use store, only: n, order
    use readers, only: read_from_module, read_from_host
    implicit none
    real(kind=8) :: x
    integer :: i
    allocate(order(2))
    order = [1, 4]
    call read_from_module(x)
    call read_from_host(i)
    print '(f5.1,1x,i2)', x, i
    n = 20
    order(2) = 6
    call read_from_module(x)
    print '(f5.1)', x
end program
