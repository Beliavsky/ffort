module counter_api
    implicit none
    interface
        function tick(counter)
            integer, intent(inout) :: counter
            integer :: tick
        end function
    end interface
end module
function tick(counter)
    implicit none
    integer, intent(inout) :: counter
    integer :: tick
    counter = counter+1
    tick = mod(counter,2)
end function
program verify_tick
    use counter_api, only: tick
    implicit none
    integer :: counter, out, i
    counter = 0
    do i=1,4
        if (tick(counter) == 1) then
            out = tick(counter)
            print '(2i4)', counter, out
        end if
    end do
end program
