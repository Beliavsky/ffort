module vector_api
    implicit none
    interface
        subroutine update(x,state,result)
            real, dimension(:), intent(in) :: x
            real, dimension(:), intent(inout) :: state
            real, dimension(:), intent(out) :: result
        end subroutine
    end interface
end module

subroutine update(x,state,result)
    implicit none
    real, intent(in) :: x(:)
    real, intent(inout) :: state(:)
    real, intent(out) :: result(:)
    state=state+x
    result=2.0*state
end subroutine

program demonstrate
    use vector_api, only: update
    implicit none
    real :: source(4), state(2), values(2)
    source=[1.0,2.0,3.0,4.0]
    state=[10.0,20.0]
    call update(source(2:4:2),state,values)
    print '(4f6.1)', state,values
end program
