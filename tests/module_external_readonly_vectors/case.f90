module sample_api
    implicit none
    interface
        subroutine combine(left,right,position,out)
            real, dimension(:), intent(in) :: left,right
            integer, intent(inout) :: position
            real, intent(out) :: out
        end subroutine
    end interface
end module

subroutine combine(left,right,position,out)
    implicit none
    real, dimension(:), intent(in) :: left,right
    integer, intent(inout) :: position
    real, intent(out) :: out
    position=position+1
    out=sum(left)+right(position)
end subroutine

program test_vectors
    use sample_api
    implicit none
    real :: x(5), y(5), total
    integer :: i
    x=[1.0, 2.0, 3.0, 4.0, 5.0]
    y=[2.0, 4.0, 6.0, 8.0, 10.0]
    i=1
    call combine(x(1:5:2),y(5:1:-2),i,total)
    print '(i0,1x,f4.1)', i,total
end program
