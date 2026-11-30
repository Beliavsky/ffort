module external_count_api
    implicit none
    interface
        function sequence(lo, hi, n)
            real, intent(in) :: lo, hi
            integer, intent(in) :: n
            real :: sequence(n)
        end function
        function shifted(n, input)
            integer, intent(in) :: n
            integer, intent(in) :: input(:)
            integer :: shifted(n)
        end function
    end interface
end module
function sequence(lo, hi, n)
    implicit none
    real, intent(in) :: lo, hi
    integer, intent(in) :: n
    real :: sequence(n)
    sequence = (lo+hi)*0.5
end function
function shifted(n, input)
    implicit none
    integer, intent(in) :: n
    integer, intent(in) :: input(:)
    integer :: shifted(n)
    shifted = input(1:n)+4
end function
program check_external_count_result
    use external_count_api, only: sequence, shifted
    implicit none
    real :: x(3), y(2), empty(0)
    integer :: z(2)
    x = sequence(2., 6., 3)
    y = sequence(1., 3., 2)
    z = shifted(2, [1,2,3])
    empty = sequence(2., 6., 0)
    print '(5f6.1,2i4)', x,y,z
end program
