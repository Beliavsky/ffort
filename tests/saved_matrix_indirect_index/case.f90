program witness
    implicit none
    call tally(1)
    call tally(2)
end program

subroutine tally(step)
    implicit none
    integer, intent(in) :: step
    integer, save :: indices(2)
    real, save :: grid(4,2)
    integer :: j
    if (step==1) then
        grid(:,:) = 0.0
        indices(1) = 3
        indices(2) = 2
    end if
    do j=1,2
        grid(indices(j),j) = grid(indices(j),j) + real(j)
    end do
    print '(8f6.1)', grid
end subroutine
