module kinds
    implicit none
    integer, parameter :: wide = selected_int_kind(18)
end module kinds

module formulas
    implicit none
    interface
        subroutine offset(x,y)
            real, intent(in) :: x
            real, intent(out) :: y
        end subroutine offset
        function area(length,width)
            use kinds
            implicit none
            integer(wide), intent(in) :: length,width
            integer(wide) :: area
        end function area
    end interface
end module formulas

program mixed
    use formulas, only: offset, area
    use kinds
    implicit none
    real :: x
    call offset(2.0,x)
    print '(i4,f7.2)', area(5_wide,9_wide),x
end program mixed

subroutine offset(x,y)
    implicit none
    real, intent(in) :: x
    real, intent(out) :: y
    y=x+0.25
end subroutine offset

function area(length,width)
    implicit none
    integer(8), intent(in) :: length,width
    integer(8) :: area
    area=length*width
end function area
