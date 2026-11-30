module extent_api
    implicit none
    interface blend
        function blend_values(left, right)
            real, intent(in), dimension(:) :: left, right
            real :: blend_values(size(left))
        end function
    end interface
end module
function blend_values(left, right)
    implicit none
    real, intent(in), dimension(:) :: left, right
    real :: blend_values(size(right))
    blend_values = 2.0*left + right
end function
program witness
    use extent_api, only : blend
    implicit none
    real :: a(3), b(3), result(3), empty(0)
    a = [3.0,1.0,2.0]
    b = [-1.0,7.0,4.0]
    result = blend(a,b)
    print '(3f6.1)', result
    result(1:2) = blend(a(2:3),b(1:2))
    print '(2f6.1)', result(1:2)
    empty = blend(a(:0),b(:0))
    if (any(a/=[3.0,1.0,2.0]).or.any(b/=[-1.0,7.0,4.0])) error stop 1
end program
