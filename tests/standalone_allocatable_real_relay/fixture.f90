module api
    implicit none
    interface transform
        subroutine transform_real(data, factor, workspace)
            real, intent(inout) :: data(:)
            integer, intent(in) :: factor
            complex, optional, target :: workspace(:)
        end subroutine
    end interface
    interface
        subroutine relay(n)
            integer, intent(in) :: n
        end subroutine
    end interface
end module

program test
    use api, only: relay
    implicit none
    call relay(3)
end program

subroutine relay(n)
    use api, only: transform
    implicit none
    integer, intent(in) :: n
    integer :: j
    real, allocatable :: data(:)
    allocate(data(n+2))
    do j=1,n+2
        data(j)=real(j)
    end do
    call transform(data(2:n+1), 3)
    print '(5f8.2)', data
    deallocate(data)
end subroutine

subroutine transform_real(data, factor, workspace)
    implicit none
    real, intent(inout) :: data(:)
    integer, intent(in) :: factor
    complex, optional, target :: workspace(:)
    data(:)=data(:)*factor
end subroutine
