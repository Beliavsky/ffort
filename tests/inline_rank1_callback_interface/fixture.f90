module model_kinds
    implicit none
    integer, parameter :: dp=kind(1.0d0)
end module
subroutine verify_inline(x, func, answer)
    use model_kinds
    implicit none
    real(dp), dimension(:), intent(in) :: x
    real(dp), intent(out) :: answer
    interface
        function func(y)
            use model_kinds
            implicit none
            real(dp), dimension(:), intent(in) :: y
            real(dp), dimension(size(y)) :: func
        end function
    end interface
    answer=sum(x)
end subroutine
program probe
    implicit none
    print '(i3)', 42
end program
