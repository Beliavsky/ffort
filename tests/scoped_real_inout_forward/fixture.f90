module relay_api
    implicit none
    interface
        subroutine outer(x)
            real, dimension(:), intent(inout) :: x
        end subroutine
        subroutine modify(x)
            real, dimension(:), intent(inout) :: x
        end subroutine
    end interface
end module

program driver
    use relay_api, only: outer
    implicit none
    real :: a(6)
    a = [99.,3.,1.,8.,2.,88.]
    call outer(a(2:5))
    print '(6f8.2)', a
end program

subroutine outer(x)
    use relay_api, only: modify
    implicit none
    real, dimension(:), intent(inout) :: x
    x = x + 1.0
    call modify(x)
    x = x - 3.0
end subroutine

subroutine modify(x)
    implicit none
    real, dimension(:), intent(inout) :: x
    x = 2.0*x
end subroutine
