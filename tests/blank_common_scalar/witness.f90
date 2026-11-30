program witness
    implicit none
    integer :: main_counter
    common main_counter
    main_counter=4
    call increment
    call increase(2)
    print '(i4)', main_counter
    call increment
    print '(i4)', main_counter
end program

subroutine increment
    implicit none
    integer :: local_counter
    common local_counter
    local_counter=local_counter+1
end subroutine

subroutine increase(amount)
    implicit none
    integer, intent(in) :: amount
    integer :: hidden_counter
    common hidden_counter
    hidden_counter=hidden_counter+amount
end subroutine
