program test_case_name
    implicit none
    integer :: case, j
    case = 3
    select case (case)
    case (1)
        case = 10
    case (3)
        case = 20
        select case (case)
        case (20)
            case = case + 1
        case default
            case = -4
        end select
    case default
        case = -1
    end select
    do j=1,2
        case = case + j
    end do
    print *, case
end program
