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
        subroutine three_panel(fn,lo,hi,answer,level)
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
    if (level == 1) then
        answer=answer+sum(fn([lo,hi]))
    else
        answer=2.0*answer+sum(fn([1.0*level]))
    end if
end subroutine


subroutine three_panel(fn,lo,hi,answer,level)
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
    if (level == 1) then
        answer=sum(fn([lo,hi]))
    else
        answer=3.0*answer+sum(fn([1.0*level]))
    end if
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
    real :: work(3)
    integer :: cell
    do cell=1,3
        call stepper(fn,lo,hi,work(cell),cell)
        if (cell < 3) work(cell+1)=work(cell)
    end do
    total=10000.0*work(1)+100.0*work(2)+work(3)
end function

function direct_map(points)
    implicit none
    real, intent(in) :: points(:)
    real :: direct_map(size(points))
    direct_map=points
end function

function shifted_map(points)
    implicit none
    real, intent(in) :: points(:)
    real :: shifted_map(size(points))
    shifted_map=2.0*points+1.0
end function

program check_staged_relay
    use nested_sample_api, only: total,one_panel,three_panel
    implicit none
    real :: v
    interface
        function direct_map(points)
            real, intent(in) :: points(:)
            real :: direct_map(size(points))
        end function
        function shifted_map(points)
            real, intent(in) :: points(:)
            real :: shifted_map(size(points))
        end function
    end interface
    v=total(direct_map,1.0,4.0,one_panel)
    print '(f10.0)',v
    v=total(shifted_map,1.0,4.0,one_panel)
    print '(f10.0)',v
    v=total(direct_map,1.0,4.0,three_panel)
    print '(f10.0)',v
    v=total(shifted_map,1.0,4.0,three_panel)
    print '(f10.0)',v
    v=total(direct_map,1.0,4.0,one_panel)
    print '(f10.0)',v
end program
