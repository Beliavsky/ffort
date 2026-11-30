program witness
    implicit none
    call driver(1)
    call driver(2)
end program

subroutine driver(which)
    implicit none
    integer, intent(in) :: which
    real, save :: basis(4), scratch(4), grid(5,2)
    if (which == 1) then
        basis(:) = 2.0
        grid(1,1) = 1.0
        grid(5,1) = 99.0
        grid(:,2) = 20.0
        scratch(:) = 9.0
    end if
    call adjust(basis,scratch,grid(:,1))
    print '(10f7.1)', grid
    print '(3f7.1)', scratch(:3)
contains
    subroutine adjust(input,output,column)
        real, intent(in) :: input(:)
        real, intent(out) :: output(:)
        real, intent(inout) :: column(:)
        output(1) = input(1) + column(1)
        output(2) = output(1) + 1.0
        output(3) = output(2) + 1.0
        column(:3) = output(:3)
        column(4) = output(3) + 1.0
    end subroutine
end subroutine
