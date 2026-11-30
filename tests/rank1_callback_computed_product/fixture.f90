module compound_operands
    implicit none
    interface outer_pair
        module procedure pair_product
    end interface
    interface spacing
        module procedure local_grid
    end interface
contains
    function pair_product(x,y)
        real(8), intent(in) :: x(:),y(:)
        real(8) :: pair_product(size(x),size(y))
        pair_product = spread(x,dim=2,ncopies=size(y))*spread(y,dim=1,ncopies=size(x))
    end function
    function local_grid(first, step, n)
        real(8), intent(in) :: first, step
        integer, intent(in) :: n
        real(8) :: local_grid(n)
        integer :: i
        do i=1,n
            local_grid(i) = first+step*(i-1)
        end do
    end function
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
    use compound_operands, only: spacing, outer_pair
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
    real(8) :: points(3)
    points = [real(lo, 8), 0.0_8, real(hi, 8)]
    vector_product(:) = matmul(cos(outer_pair(spacing(0.0_8,0.0_8,n),points)), &
        transform(real(points, 4)))*3.0_8/n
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
            real, intent(in) :: x(:)
            real :: decreasing(size(x))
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
    implicit none
    real, intent(in) :: x(:)
    real :: decreasing(size(x))
    decreasing = 2.0-x
end function
