module saved_path
    implicit none
    real, pointer :: coords(:), history(:,:)
contains
    subroutine open_path(n)
        integer, intent(in) :: n
        nullify(coords,history)
        allocate(coords(n),history(2,n))
    end subroutine
    subroutine assert_released()
        if (associated(coords)) error stop 'vector still associated'
        if (associated(history)) error stop 'matrix still associated'
    end subroutine
end module

module path_caller
    implicit none
contains
    real function run_path(x)
        real, intent(in) :: x(:)
        interface
            function drop_path(v)
                implicit none
                real, intent(in) :: v(:)
                real :: drop_path(size(v))
            end function
        end interface
        run_path=sum(drop_path(x))
    end function
end module

function drop_path(x)
    use saved_path, only: coords,history
    implicit none
    real, intent(in) :: x(:)
    real :: drop_path(size(x))
    if (associated(coords)) deallocate(coords,history)
    drop_path=x*2.0
end function

program paired_release
    use saved_path
    use path_caller
    implicit none
    real :: x(3), total
    x=[1.0,2.0,3.0]
    call open_path(3)
    total=run_path(x)
    call assert_released()
    print '(f8.2)',total
    total=run_path(x)
    call assert_released()
    print '(f8.2)',total
    call open_path(3)
    total=run_path(x)
    call assert_released()
    print '(f8.2)',total
end program
