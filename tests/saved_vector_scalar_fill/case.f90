module state
    implicit none
contains
    subroutine fill(mode)
        integer, intent(in) :: mode
        real, save :: a(5)
        integer, save :: n, previous
        if (mode == 1) then
            n = 2
            previous = 3
            a(:) = 0.0
            a(1:max(n,previous)) = 1.0
        else
            a(min(n,previous):) = 2.0
        end if
        print '(5f5.1)', a
    end subroutine
end module

program witness
    use state, only: fill
    implicit none
    call fill(1)
    call fill(2)
end program
