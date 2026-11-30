module paths
    implicit none
    real, pointer :: points(:), states(:,:)
contains
    subroutine store_path(initial, n)
        real, intent(in) :: initial(:)
        integer, intent(in) :: n
        nullify(points, states)
        allocate(points(n))
        allocate(states(size(initial),size(points)))
        points=2.0
        states=0.0
        states(2,n)=points(n)+1.0
    end subroutine

    subroutine clear_path()
        deallocate(states, points)
    end subroutine
end module

program witness
    use paths, only: store_path, clear_path, points, states
    implicit none
    real :: a(3), b(5)
    call store_path(a,2)
    print '(2i3,2f8.3)', size(states,1), size(states,2), points(2), states(2,2)
    call clear_path()
    call store_path(b,4)
    print '(2i3,2f8.3)', size(states,1), size(states,2), points(4), states(2,4)
    call clear_path()
end program
