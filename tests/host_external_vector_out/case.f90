module interfaces
    implicit none
    interface fill
        subroutine fill_scalar(x)
            real, intent(out) :: x
        end subroutine
        subroutine fill_vector(x)
            real, intent(out) :: x(:)
        end subroutine
    end interface
    interface relay
        subroutine do_relay(y)
            real, intent(inout) :: y(:)
        end subroutine
    end interface
end module
subroutine fill_scalar(x)
    implicit none
    real, intent(out) :: x
    x=8
end subroutine
subroutine fill_vector(x)
    implicit none
    real, intent(out) :: x(:)
    integer :: j
    do j=1,size(x)
        x(j)=real(j)
    end do
end subroutine
subroutine do_relay(y)
    use interfaces, only: fill
    implicit none
    real, intent(inout) :: y(:)
    call worker()
contains
    subroutine worker()
        real :: scratch(size(y))
        call fill(scratch)
        y=2.0*scratch
    end subroutine
end subroutine
program probe
    use interfaces, only: relay
    implicit none
    real :: out(3), empty(0)
    out = 0.0
    call relay(out)
    call relay(empty)
    print '(3f6.1)',out
end program
