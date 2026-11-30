module measure_api
    implicit none
    interface
        subroutine measure(grid,height,point,value,delta)
            real, intent(in) :: grid(:),height(:),point
            real, intent(out) :: value,delta
        end subroutine
        subroutine summarize(grid,height,point,total,delta)
            real, intent(in) :: grid(:),height(:),point
            real, intent(out) :: total,delta
        end subroutine
    end interface
end module

subroutine measure(grid,height,point,value,delta)
    implicit none
    real, intent(in) :: grid(:),height(:),point
    real, intent(out) :: value,delta
    value=point+grid(2)+10.0*height(2)
    delta=grid(1)-height(1)
end subroutine

subroutine summarize(grid,height,point,total,delta)
    use measure_api, only: measure
    implicit none
    real, intent(in) :: grid(:),height(:),point
    real, intent(out) :: total,delta
    real :: scratch(size(grid))
    integer :: cell
    scratch=123.0
    cell=2
    call measure(grid(2:4),height(2:4),point,scratch(cell),delta)
    total=scratch(1)+scratch(2)
end subroutine

program test_measure
    use measure_api, only: summarize
    implicit none
    real :: grid(4),height(4),total,delta
    grid=[1.0,2.0,3.0,4.0]
    height=[10.0,20.0,30.0,40.0]
    call summarize(grid,height,0.5,total,delta)
    print '(2f9.1)',total,delta
end program
