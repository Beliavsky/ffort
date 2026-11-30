module work
    implicit none
contains
    subroutine fill(mode)
        integer, intent(in) :: mode
        real, save :: a(3,4)
        integer :: column, limit
        real, parameter :: marker = 4.0
        if (mode == 1) then
            a(:,:) = 0.0
            a(2,:) = 1.0
            column = 4
            a(:,column) = marker
            limit = 3
            a(3:limit,2:3) = 2.0
        else
            a(2:1,:) = 99.0
        end if
        print '(12f4.0)', a
    end subroutine
end module

program witness
    use work, only: fill
    implicit none
    call fill(1)
    call fill(2)
end program
