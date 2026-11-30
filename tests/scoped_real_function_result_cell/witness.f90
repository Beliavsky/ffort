module index_api
    implicit none
contains
    function first_min(grid)
        real, intent(in) :: grid(:)
        integer :: first_min,ind(1)
        ind=minloc(grid(:))
        first_min=ind(1)
    end function
end module

module chart_api
    implicit none
    interface
        subroutine record_at(grid,height,point,value,delta)
            real, intent(in) :: grid(:),height(:),point
            real, intent(out) :: value,delta
        end subroutine
        function chart(grid,height)
            real, intent(in) :: grid(:),height(:)
            real :: chart(size(grid))
        end function
    end interface
end module

subroutine record_at(grid,height,point,value,delta)
    use index_api, only: first_min
    implicit none
    real, intent(in) :: grid(:),height(:),point
    real, intent(out) :: value,delta
    integer :: ind
    ind=first_min(abs(grid-point))
    value=point+grid(ind)+height(ind)
    delta=grid(ind)-point
end subroutine

function chart(grid,height)
    use chart_api, only: record_at
    implicit none
    real, intent(in) :: grid(:),height(:)
    real :: chart(size(grid)),delta
    integer :: cell
    chart=-99.0
    cell=2
    call record_at(grid,height,2.5,chart(cell),delta)
end function

program run_chart
    use chart_api, only: chart
    implicit none
    real :: grid(4),height(4),out(4)
    grid=[1.0,2.0,3.0,4.0]
    height=[10.0,20.0,30.0,40.0]
    out=chart(grid,height)
    print '(4f9.1)',out
end program
