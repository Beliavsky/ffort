subroutine choose(problem,value)
    implicit none
    integer :: problem,value
    if (problem == 1) then
        call set_seven(value)
    else if (problem == 2) then
        call set_nine(value)
    else
        write (*,'(a,i0)') 'unknown scalar: ',problem
        stop 1
    end if
end subroutine
subroutine set_seven(value)
    implicit none
    integer :: value
    value=7
end subroutine
subroutine set_nine(value)
    implicit none
    integer :: value
    value=9
end subroutine
program tester
    implicit none
    integer :: value,problem
    problem=1
    call choose(problem,value)
    print '(2i5)',problem,value
    problem=2
    call choose(problem,value)
    print '(2i5)',problem,value
end program
