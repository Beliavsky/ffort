module interfaces
    implicit none
    interface compute
        function vector(x)
            real(8), intent(in) :: x(:)
            real(8) :: vector(size(x))
        end function
    end interface
contains
    subroutine assert_ok(ok, message)
        logical, intent(in) :: ok
        character(*), intent(in) :: message
        if (.not.ok) then
            print *, message
            error stop 1
        end if
    end subroutine
end module
program witness
    use interfaces, only: compute
    implicit none
    real(8) :: x(4), y(4)
    x=[0.0_8,1.0_8,2.0_8,0.0_8]
    y=0.0_8
    where (x>0.0_8) y=compute(x+1.0_8)+log(x)
    if (abs(y(3)-(6.0_8+log(2.0_8)))>1.0e-12_8) error stop 2
    if (y(1)/=0.0_8 .or. y(4)/=0.0_8) error stop 3
    print '(4f10.5)',y
end program
function vector(x)
    use interfaces, only: assert_ok
    implicit none
    real(8), intent(in) :: x(:)
    real(8) :: vector(size(x))
    call assert_ok(all(x>0.0_8),'all function arguments must be positive')
    vector=2.0_8*x
end function
