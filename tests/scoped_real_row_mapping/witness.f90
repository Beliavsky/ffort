module row_operations
    implicit none
    interface
        subroutine map_line(axis,line,left_edge,right_edge,mapped)
            implicit none
            real, intent(in) :: axis(:),line(:),left_edge,right_edge
            real, intent(out) :: mapped(:)
        end subroutine
        subroutine map_grid(axis,grid,mapped)
            implicit none
            real, intent(in) :: axis(:),grid(:,:)
            real, intent(out) :: mapped(:,:)
        end subroutine
    end interface
end module

subroutine map_line(axis,line,left_edge,right_edge,mapped)
    implicit none
    real, intent(in) :: axis(:),line(:),left_edge,right_edge
    real, intent(out) :: mapped(:)
    mapped=line+axis+left_edge-right_edge
end subroutine

subroutine map_grid(axis,grid,mapped)
    use row_operations, only: map_line
    implicit none
    real, intent(in) :: axis(:),grid(:,:)
    real, intent(out) :: mapped(:,:)
    integer :: i
    do i=1,size(grid,1)
        call map_line(axis,grid(i,:),3.0,1.0,mapped(i,:))
    end do
end subroutine

program verify_rows
    use row_operations, only: map_grid
    implicit none
    real :: axis(4),grid(3,4),mapped(3,4)
    axis=[1.0,2.0,3.0,4.0]
    grid=2.0
    grid(2,:)=7.0
    grid(3,:)=11.0
    call map_grid(axis,grid,mapped)
    print '(12f6.1)',mapped
    print '(12f6.1)',grid
end program
