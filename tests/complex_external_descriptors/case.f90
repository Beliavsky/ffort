module interfaces
    implicit none
    interface stage
        subroutine stage32(a)
            complex(4), intent(inout) :: a(:,:)
        end subroutine
        subroutine stage64(a)
            complex(8), intent(inout) :: a(:,:)
        end subroutine
    end interface
    interface transform
        subroutine transform32(x)
            complex(4), intent(inout) :: x(:)
        end subroutine
        subroutine transform64(x)
            complex(8), intent(inout) :: x(:)
        end subroutine
    end interface
end module
program witness
    use interfaces, only: transform
    implicit none
    complex(4) :: x(4)
    complex(8) :: y(4)
    x=cmplx(1.,2.)
    y=cmplx(3.0_8,4.0_8,kind=8)
    call transform(x)
    call transform(y)
    if(any(x/=cmplx(3.,1.))) error stop 1
    if(any(y/=cmplx(6.0_8,1.0_8,kind=8))) error stop 2
    print '(4f6.1)',real(x(1)),aimag(x(1)),real(y(1)),aimag(y(1))
end program
subroutine transform32(x)
    use interfaces, only: stage
    implicit none
    complex(4), intent(inout) :: x(:)
    complex(4), allocatable :: a(:,:)
    allocate(a(2,2))
    a=reshape(x,[2,2])
    call stage(a)
    x=reshape(a,[4])
    deallocate(a)
end subroutine
subroutine transform64(x)
    use interfaces, only: stage
    implicit none
    complex(8), intent(inout) :: x(:)
    complex(8), allocatable :: a(:,:)
    allocate(a(2,2))
    a=reshape(x,[2,2])
    call stage(a=a)
    x=reshape(a,[4])
    deallocate(a)
end subroutine
subroutine stage32(a)
    implicit none
    complex(4), intent(inout) :: a(:,:)
    a=a+cmplx(2.,-1.)
end subroutine
subroutine stage64(a)
    implicit none
    complex(8), intent(inout) :: a(:,:)
    a=a+cmplx(3.0_8,-3.0_8,kind=8)
end subroutine
