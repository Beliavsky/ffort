module measure_api
    implicit none
    interface
        subroutine measure(grid,height,point,value,delta)
            real, intent(in) :: grid(:),height(:),point
            real, intent(out) :: value,delta
        end subroutine
        function summarize(point)
            real, intent(in) :: point
            real :: summarize
        end function
    end interface
end module

subroutine measure(grid,height,point,value,delta)
    implicit none
    real, intent(in) :: grid(:),height(:),point
    real, intent(out) :: value,delta
    value=point+grid(2)+10.0*height(2)
    delta=grid(1)-height(1)
end subroutine

function summarize(point)
    use measure_api, only: measure
    implicit none
    real, intent(in) :: point
    real :: summarize,delta,grid(4),height(4)
    grid=[1.0,2.0,3.0,4.0]
    height=[10.0,20.0,30.0,40.0]
    call measure(grid(2:4),height(2:4),point,summarize,delta)
    summarize=summarize+delta
end function

program test_measure
    use measure_api, only: summarize
    implicit none
    real :: total
    total=summarize(0.5)
    print '(f9.1)',total
end program
