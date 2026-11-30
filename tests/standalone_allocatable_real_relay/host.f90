module helpers
    implicit none
contains
    subroutine report(n)
        integer, intent(in) :: n
        print '(i6)', n
    end subroutine
end module

module declarations
    implicit none
    interface
        subroutine wrapper(n)
            integer, intent(in) :: n
        end subroutine
    end interface
end module

program witness
    use declarations, only: wrapper
    implicit none
    call wrapper(19)
end program

subroutine wrapper(n)
    use helpers, only: report
    implicit none
    integer, intent(in) :: n
    call child(n)
contains
    subroutine child(k)
        implicit none
        integer, intent(in) :: k
        call report(k)
    end subroutine
end subroutine
