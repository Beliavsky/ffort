module api
    implicit none
    interface combine
        function combine_vector(a,x)
            real(8), intent(in) :: a(:)
            real(8), intent(in) :: x(:)
            real(8) :: combine_vector(size(x))
        end function
    end interface
    interface transform
        function transform_vector(x)
            real(8), intent(in) :: x(:)
            real(8) :: transform_vector(size(x))
        end function
    end interface
end module

function combine_vector(a,x)
    implicit none
    real(8), intent(in) :: a(:)
    real(8), intent(in) :: x(:)
    real(8) :: combine_vector(size(x))
    combine_vector = a + x
end function

function transform_vector(x)
    use api, only: combine
    implicit none
    real(8), intent(in) :: x(:)
    real(8) :: transform_vector(size(x))
    transform_vector = combine(spread(0.5_8,1,size(x)), x**2)
end function

program probe
    use api, only: transform
    implicit none
    real(8) :: x(4), answer(4), empty(0)
    x = [2.0_8, -1.0_8, 0.0_8, -2.0_8]
    answer = transform(x)
    print '(4f7.2)', answer
    print '(4f7.2)', x
    empty = transform(empty)
    print '(i2)', size(empty)
end program
