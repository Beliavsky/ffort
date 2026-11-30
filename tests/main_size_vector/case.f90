module inquiries
    implicit none
contains
    integer function count_items(a)
        integer, intent(in) :: a(:)
        count_items = size(a)
    end function
end module

program size_vector
    use inquiries, only: count_items
    implicit none
    integer, parameter :: n = 4
    real, dimension(n) :: x,size
    integer :: i
    x = 10.0
    size = x + 2.0
    size(1) = 1.0
    size(2:n) = size(2:n) + 1.0
    print '(4i4)', (int(size(i)), i=1,n)
    print '(i4)', count_items([1,2,3,4])
end program
