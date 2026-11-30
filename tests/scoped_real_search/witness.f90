module lookup_api
    implicit none
    interface
        function count_small(items,pivot)
            implicit none
            real, intent(in) :: items(:),pivot
            integer :: count_small
        end function
        function compute(items,pivot)
            implicit none
            real, intent(in) :: items(:),pivot
            real :: compute
        end function
    end interface
end module

function count_small(items,pivot)
    implicit none
    real, intent(in) :: items(:),pivot
    integer :: count_small
    integer :: i,n
    logical :: keep
    i=1
    n=size(items)
    count_small=0
    do
        if(i>n) exit
        keep=items(i)<pivot
        if(keep .eqv. .true.) count_small=count_small+1
        i=i+1
    end do
end function

function compute(items,pivot)
    use lookup_api, only: count_small
    implicit none
    real, intent(in) :: items(:),pivot
    real :: compute
    integer :: count_value
    count_value=count_small(items,pivot)
    compute=real(count_value)+0.25
end function

program main
    use lookup_api, only: compute
    implicit none
    real :: a(6),r
    a=[2.0,13.0,4.0,6.0,10.0,5.0]
    r=compute(a,7.0)
    print '(f8.2)',r
end program
