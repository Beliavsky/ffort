program test_case_array_name
    implicit none
    integer :: case(2)
    case = [3, 4]
    select case (case(1))
    case (3)
        case(1) = case(1) + case(2)
    case default
        case(1) = -1
    end select
    print '(2i3)', case
end program
