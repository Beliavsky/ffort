module catch_all
    implicit none
contains
    subroutine take_anything(x)
        class(*), intent(in) :: x
    end subroutine
end module
program user
    use catch_all
    implicit none
    call take_anything(1)
end program
