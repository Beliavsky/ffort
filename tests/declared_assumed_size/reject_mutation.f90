program test_mutation
    implicit none
    real(8) :: a(2)
    a=[1d0,2d0]
    call change(a)
end program
subroutine change(a)
    implicit none
    real(8) :: a(*)
    a(1)=9d0
end subroutine
