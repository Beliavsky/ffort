module product_kinds
    implicit none
    integer, parameter :: sp = kind(0.0)
end module
module auxiliary_util
    use product_kinds
    implicit none
contains
    subroutine not_called
        print *, "unexpected auxiliary call"
    end subroutine
end module
module product_api
    implicit none
    interface
        function vector_product(lo, hi, n, transform)
            real, intent(in) :: lo, hi
            integer, intent(in) :: n
            real :: vector_product(n)
            interface
                function transform(x)
                    real, intent(in) :: x(:)
                    real :: transform(size(x))
                end function
            end interface
        end function
    end interface
end module
function vector_product(lo, hi, n, transform)
    use product_kinds
    implicit none
    real, intent(in) :: lo, hi
    integer, intent(in) :: n
    real :: vector_product(n)
    interface
        function transform(x)
            real, intent(in) :: x(:)
            real :: transform(size(x))
        end function
    end interface
    real(8) :: matrix(2,3), points(3)
    matrix = reshape([16777217.0_8, 0.0_8, -16777216.0_8, 1.0_8, 0.0_8, 2.0_8], [2,3])
    points = [real(lo, 8), 0.0_8, real(hi, 8)]
    vector_product(:) = matmul(matrix, transform(real(points, sp)))
end function
program check_product
    use product_api, only: vector_product
    implicit none
    interface
        function affine(x)
            real, intent(in) :: x(:)
            real :: affine(size(x))
        end function
    end interface
    interface
        function decreasing(x)
            use product_kinds
            use auxiliary_util
            real(sp), intent(in) :: x(:)
            real(sp) :: decreasing(size(x))
        end function
    end interface
    real :: out(4)
    out = -1.
    out(:2) = vector_product(0., 4., 2, affine)
    out(3:) = vector_product(0., 4., 2, decreasing)
    print '(4f7.2)', out
end program
function affine(x)
    implicit none
    real, intent(in) :: x(:)
    real :: affine(size(x))
    affine = 2.0*x+1.0
end function
function decreasing(x)
    use product_kinds
    use auxiliary_util
    implicit none
    real(sp), intent(in) :: x(:)
    real(sp) :: decreasing(size(x))
    decreasing = 2.0_sp-x**2/4.0_sp+sin(0.0_sp*x)
end function
