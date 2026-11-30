module declarations
    implicit none
    interface
        subroutine outer(item)
            integer, intent(out) :: item
        end subroutine
    end interface
end module

program witness
    use declarations, only: outer
    implicit none
    integer :: i, result
    do i=1,3
        call outer(result)
        print '(i6)', result
    end do
end program

subroutine outer(item)
    implicit none
    integer, intent(out) :: item
    integer :: local
    call inner(local)
    item = local
contains
    subroutine inner(value)
        implicit none
        integer, intent(out) :: value
        integer :: table(3) = [1, 2, 6]
        value = table(2) + table(3)
        table(2) = table(2) + 10
    end subroutine
end subroutine
