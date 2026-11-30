module kinds
    implicit none
    private
    public :: dp
    integer, parameter :: dp = selected_real_kind(15, 307)
end module kinds
module facade
    use kinds, only : wp => dp
    implicit none
    private
    public :: wp
end module facade
program demo
    use facade, only : wp
    implicit none
    real(wp), parameter :: value = 1.25_wp
    print '(f8.2)', value
end program demo
