module sample_path
    implicit none
    real, allocatable :: points(:), states(:,:)
end module

subroutine store_path(nrow,npoint)
    use sample_path, only: points, states
    implicit none
    integer, intent(in) :: nrow, npoint
    integer :: j
    if (allocated(points)) deallocate(points)
    if (allocated(states)) deallocate(states)
    allocate(points(npoint))
    allocate(states(nrow,npoint))
    do j=1,npoint
        points(j)=real(j)
        states(:,j)=real(10*j+nrow)
    end do
end subroutine

program witness
    use sample_path, only: points, states
    implicit none
    call store_path(2,4)
    if (size(states,1)/=2.or.size(states,2)/=4.or.size(points)/=4) error stop 1
    if (any(points/=[1.0,2.0,3.0,4.0]).or.any(states(:,4)/=42.0)) error stop 2
    print '(2f7.2)', states(:,4)
    call store_path(3,3)
    if (size(states,1)/=3.or.size(states,2)/=3.or.size(points)/=3) error stop 3
    if (any(points/=[1.0,2.0,3.0]).or.any(states(:,3)/=33.0)) error stop 4
    print '(3f7.2)', states(:,3)
end program
