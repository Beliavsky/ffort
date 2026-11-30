module arrays_api
    implicit none
    interface
        subroutine update(a,p)
            real, dimension(:,:), intent(inout) :: a
            integer, dimension(:), intent(out) :: p
        end subroutine
    end interface
end module
subroutine update(a,p)
    implicit none
    real, intent(inout) :: a(:,:)
    integer, intent(out) :: p(:)
    integer :: j
    do j=1,size(p)
        p(j)=size(a,1)+j
        a(:,j)=a(:,j)+real(j)
    end do
end subroutine
program example
    use arrays_api, only: update
    implicit none
    real :: a(2,2)
    integer :: p(2)
    a=5.0
    call update(a,p)
    print '(2i3,4f5.1)',p,a
end program
