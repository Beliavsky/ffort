module paths
    implicit none
    real, pointer :: points(:), states(:,:)
    integer :: saved_count
    real :: scale
    logical, save :: store_steps=.true.
end module

subroutine store_path(n)
    use paths
    implicit none
    integer, intent(in) :: n
    saved_count=0
    scale=2.0
    nullify(points, states)
    if (store_steps) then
        allocate(points(n), states(2,n))
        points=scale
        states=0.0
        states(2,n)=points(n)+1.0
        saved_count=n
    end if
end subroutine

subroutine clear_path()
    use paths
    implicit none
    deallocate(states, points)
end subroutine

program witness
    use paths
    implicit none
    call store_path(2)
    print '(i2,2f8.3)', saved_count, points(2), states(2,2)
    call clear_path()
    call store_path(4)
    print '(i2,2f8.3)', saved_count, points(4), states(2,4)
    call clear_path()
end program
