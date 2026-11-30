module interfaces
    implicit none
    interface work
        subroutine inner(a)
            complex(8), intent(inout) :: a(:)
        end subroutine
    end interface
    interface
        subroutine outer(x)
            complex(8), intent(out) :: x(:)
        end subroutine
    end interface
end module
program witness
    use interfaces, only: outer
    implicit none
    complex(8) :: y(3)
    call outer(y)
    if(any(y/=cmplx(11.0_8,-3.0_8,kind=8))) error stop 1
    print '(2f6.1)',real(y(2)),aimag(y(2))
end program
subroutine outer(x)
    use interfaces, only: work
    implicit none
    complex(8), intent(out) :: x(:)
    x=cmplx(10.0_8,1.0_8,kind=8)
    call work(x)
end subroutine
subroutine inner(a)
    implicit none
    complex(8), intent(inout) :: a(:)
    a=a+cmplx(1.0_8,-4.0_8,kind=8)
end subroutine
