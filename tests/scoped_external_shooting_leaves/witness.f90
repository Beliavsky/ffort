module shooting_api
    implicit none
    real :: left_time
    interface
        subroutine probe(v,res)
            implicit none
            real, intent(in) :: v(:)
            real, intent(out) :: res(:)
        end subroutine
    end interface
end module

subroutine probe(v,res)
    use shooting_api, only: left_time
    implicit none
    real, intent(in) :: v(:)
    real, intent(out) :: res(:)
    real :: work(size(v)), score(size(v))
    interface
        subroutine load_left(t,x,y)
            implicit none
            real, intent(in) :: t
            real, intent(in) :: x(:)
            real, intent(out) :: y(:)
        end subroutine
        subroutine add_slope(t,x,y)
            implicit none
            real, intent(in) :: t
            real, intent(in) :: x(:)
            real, intent(out) :: y(:)
        end subroutine
    end interface
    call load_left(left_time,v,work)
    call add_slope(2.0,work,score)
    res=score
end subroutine

subroutine load_left(t,x,y)
    implicit none
    real, intent(in) :: t
    real, intent(in) :: x(:)
    real, intent(out) :: y(:)
    y=x+t
end subroutine

subroutine add_slope(t,x,y)
    implicit none
    real, intent(in) :: t
    real, intent(in) :: x(:)
    real, intent(out) :: y(:)
    y=x+[t,2*t,0.0]
end subroutine

program shooting_leaves
    use shooting_api, only: probe,left_time
    implicit none
    real :: point(3), residual(3)
    left_time=-1.0
    point=[4.0,8.0,11.0]
    call probe(point,residual)
    print '(6f8.2)',point,residual
end program
