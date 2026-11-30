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
    vector_product(:) = matmul(matrix, transform(real(points, 4)))
end function
program check_product
    use product_api, only: vector_product
    implicit none
    interface
        function affine(x)
            real, intent(in) :: x(:)
            real :: affine(size(x))
        end function
        function score(x)
            real, intent(in) :: x
            real :: score
        end function
        function decreasing(x)
            real, intent(in) :: x(:)
            real :: decreasing(size(x))
        end function
    end interface
    real :: out(4)
    out = -1.
    out(:2) = vector_product(0., 4., 2, affine)
    out(3:) = vector_product(0., 4., 2, decreasing)
    print '(4f7.2)', out
    print '(f7.2)', score(out(1))
end program
function affine(x)
    implicit none
    real, intent(in) :: x(:)
    real :: affine(size(x))
    affine = 2.0*x+1.0
end function
function decreasing(x)
    implicit none
    real, intent(in) :: x(:)
    real :: decreasing(size(x))
    decreasing = 2.0-x
end function
function score(x)
    implicit none
    real, intent(in) :: x
    real :: score
    score = 5.0*x
end function
