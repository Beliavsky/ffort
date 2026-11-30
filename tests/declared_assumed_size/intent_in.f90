module report_mod
    implicit none
contains
    subroutine report(n,a)
        integer,intent(in) :: n
        integer,intent(in) :: a(*)
        print *,a(1),sum(a(n:1:-1))
    end subroutine
end module
program witness
    use report_mod
    implicit none
    integer :: a(10:13)
    a=[3,4,5,6]
    call report(4,a)
end program
