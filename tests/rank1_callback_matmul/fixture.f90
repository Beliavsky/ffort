module callback_product_api
    implicit none
    interface
        subroutine apply_product(input, transform)
            real, intent(in) :: input(:)
            interface
                function transform(x)
                    real, intent(in) :: x(:)
                    real :: transform(size(x))
                end function
            end interface
        end subroutine
    end interface
end module
subroutine apply_product(input, transform)
    implicit none
    real, intent(in) :: input(:)
    interface
        function transform(x)
            real, intent(in) :: x(:)
            real :: transform(size(x))
        end function
    end interface
    integer, parameter :: sp = 4
    real(8) :: matrix(2,3), points(3)
    real :: result(2)
    matrix = reshape([16777217.0_8, 0.0_8, -16777216.0_8, 1.0_8, 0.0_8, 2.0_8], [2,3])
    points = real(input, 8)
    result = matmul(matrix, transform(real(points, sp)))
    print '(2f7.2)', result
    result = matmul(matrix, transform(real(points+cos(0.0_8*points)-1.0_8, sp)))
    print '(2f7.2)', result
end subroutine
function affine(x)
    implicit none
    real, intent(in) :: x(:)
    real :: affine(size(x))
    affine = 2.0*x+1.0
end function
program callback_product
    use callback_product_api, only: apply_product
    implicit none
    interface
        function affine(x)
            real, intent(in) :: x(:)
            real :: affine(size(x))
        end function
    end interface
    real :: points(3)
    points = [0., 0., 4.]
    call apply_product(points, affine)
    if (any(points /= [0., 0., 4.])) error stop 12
end program
