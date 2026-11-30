module model_math
    implicit none
    private
    public :: transformed
    interface transformed
        module procedure from_real, from_integer
    end interface
contains
    integer function from_real(x)
        real, intent(in) :: x
        from_real = int(x) - 1
    end function
    integer function from_integer(x)
        integer, intent(in) :: x
        from_integer = x + 10
    end function
end module

integer function calculate(x)
    use model_math, only: transformed
    implicit none
    integer, intent(in) :: x
    calculate = transformed(x) + transformed(real(x))
end function

program run_generic
    implicit none
    integer, external :: calculate
    integer :: answer
    answer = calculate(5)
    print '(i0)', answer
end program
