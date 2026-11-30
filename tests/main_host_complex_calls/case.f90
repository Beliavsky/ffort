module interfaces
    implicit none
    interface work
        subroutine transform(a)
            complex(8), intent(inout) :: a(:)
        end subroutine
    end interface
    interface
        subroutine combine(x,a)
            real(8), intent(in) :: x(:)
            complex(8), intent(out) :: a(:)
        end subroutine
    end interface
end module
program witness
    use interfaces, only: work,combine
    implicit none
    real(8) :: x(3), result
    x=[1.0_8,2.0_8,3.0_8]
    call wrapper(x,result)
    if(result/=6.0_8) error stop 1
    print '(f6.1)',result
contains
    subroutine wrapper(r,out)
        real(8), intent(in) :: r(:)
        real(8), intent(out) :: out
        complex(8) :: a(size(r))
        integer :: n
        n=size(r)
        call combine(r,a(1:n))
        call work(a(1:n))
        out=real(a(n),kind=8)
    end subroutine
end program
subroutine transform(a)
    implicit none
    complex(8), intent(inout) :: a(:)
    a=2.0_8*a
end subroutine
subroutine combine(x,a)
    implicit none
    real(8), intent(in) :: x(:)
    complex(8), intent(out) :: a(:)
    a=cmplx(x,-x,kind=8)
end subroutine
