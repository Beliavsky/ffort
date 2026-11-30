module declarations
    implicit none
    interface
        subroutine get_moments(values, average, variance)
            real, intent(in) :: values(:)
            real, intent(out) :: average, variance
        end subroutine
        subroutine relay(values, centered, variance)
            real, intent(in) :: values(:)
            real, intent(out) :: centered, variance
        end subroutine
    end interface
end module

program witness
    use declarations, only: relay
    implicit none
    real :: x(4), result, var
    x = [1.0, 2.0, 3.0, 4.0]
    call relay(x, result, var)
    print '(2f12.6)', result,var
end program

subroutine relay(values, centered, variance)
    use declarations, only: get_moments
    implicit none
    real, intent(in) :: values(:)
    real, intent(out) :: centered, variance
    real :: average, var
    call get_moments(values, average, var)
    centered = values(1) - average
    variance = var
end subroutine

subroutine get_moments(values, average, variance)
    implicit none
    real, intent(in) :: values(:)
    real, intent(out) :: average, variance
    real :: residual(size(values))
    average = sum(values)/size(values)
    residual = values - average
    variance = dot_product(residual,residual)/(size(values)-1)
end subroutine
