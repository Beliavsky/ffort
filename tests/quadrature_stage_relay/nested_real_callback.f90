module nested_sample_api
    implicit none
    interface
        subroutine one_panel(fn,lo,hi,answer,level)
            real, intent(in) :: lo,hi
            real, intent(inout) :: answer
            integer, intent(in) :: level
            interface
                function fn(points)
                    real, intent(in) :: points(:)
                    real :: fn(size(points))
                end function
            end interface
        end subroutine
        function total(fn,lo,hi,stepper)
            real, intent(in) :: lo,hi
            real :: total
            interface
                function fn(points)
                    real, intent(in) :: points(:)
                    real :: fn(size(points))
                end function
                subroutine stepper(map,a,b,answer,level)
                    real, intent(in) :: a,b
                    real, intent(inout) :: answer
                    integer, intent(in) :: level
                    interface
                        function map(points)
                            real, intent(in) :: points(:)
                            real :: map(size(points))
                        end function
                    end interface
                end subroutine
            end interface
        end function
    end interface
end module

subroutine one_panel(fn,lo,hi,answer,level)
    implicit none
    real, intent(in) :: lo,hi
    real, intent(inout) :: answer
    integer, intent(in) :: level
    interface
        function fn(points)
            real, intent(in) :: points(:)
            real :: fn(size(points))
        end function
    end interface
    answer=0.5*(hi-lo)*sum(fn([lo,hi]))
end subroutine

function total(fn,lo,hi,stepper)
    implicit none
    real, intent(in) :: lo,hi
    real :: total
    interface
        function fn(points)
            real, intent(in) :: points(:)
            real :: fn(size(points))
        end function
        subroutine stepper(map,a,b,answer,level)
            real, intent(in) :: a,b
            real, intent(inout) :: answer
            integer, intent(in) :: level
            interface
                function map(points)
                    real, intent(in) :: points(:)
                    real :: map(size(points))
                end function
            end interface
        end subroutine
    end interface
    real :: work(2)
    integer :: cell
    work=[0.0,20.0]
    cell=1
    call stepper(fn,lo,hi,work(cell),1)
    total=work(1)+work(2)
end function

function twice(points)
    implicit none
    real, intent(in) :: points(:)
    real :: twice(size(points))
    twice=2.0*points
end function

program check_forward
    use nested_sample_api, only: total,one_panel
    implicit none
    real :: v
    interface
        function twice(points)
            real, intent(in) :: points(:)
            real :: twice(size(points))
        end function
    end interface
    v=total(twice,1.0,3.0,one_panel)
    print '(f8.2)',v
end program
