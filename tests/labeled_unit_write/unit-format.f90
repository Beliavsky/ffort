module printer_mod
contains
    subroutine show(lout)
        implicit none
        integer, intent(in) :: lout
        write(lout, 80)
        write(unit=lout, fmt=90) 23
        write(unit=(lout+0), &
            fmt=090) 42
80      format(/,'HEADER')
90      format('VALUE:', i3)
    end subroutine
end module
program demonstrate
    use printer_mod, only: show
    implicit none
    integer :: n
    n = 6
    call show(n)
    write(6, 90) 'LAST'
90  format('TEXT:', a)
end program
