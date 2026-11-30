! Authored fixed-step diagnostic: scope and writeback, not an adaptive solver.
module kernels
    implicit none
    interface
        subroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)
            implicit none
            real, intent(inout) :: y(:)
            real, intent(in) :: t0,t1,eps,h0,hmin
            interface
                subroutine slope(t,y,dy)
                    implicit none
                    real, intent(in) :: t
                    real, intent(in) :: y(:)
                    real, intent(out) :: dy(:)
                end subroutine
                !BL
                subroutine step(y,dy,t,h,eps,scale,used,next,slope)
                    implicit none
                    real, intent(inout) :: y(:)
                    real, intent(in) :: dy(:)
                    real, intent(inout) :: t
                    real, intent(in) :: h,eps
                    real, intent(in) :: scale(:)
                    real, intent(out) :: used,next
                    interface
                        subroutine slope(t,y,dy)
                            implicit none
                            real, intent(in) :: t
                            real, intent(in) :: y(:)
                            real, intent(out) :: dy(:)
                        end subroutine
                    end interface
                end subroutine
            end interface
        end subroutine
        subroutine step(y,dy,t,h,eps,scale,used,next,slope)
            implicit none
            real, intent(inout) :: y(:)
            real, intent(in) :: dy(:)
            real, intent(inout) :: t
            real, intent(in) :: h,eps
            real, intent(in) :: scale(:)
            real, intent(out) :: used,next
            interface
                subroutine slope(t,y,dy)
                    implicit none
                    real, intent(in) :: t
                    real, intent(in) :: y(:)
                    real, intent(out) :: dy(:)
                end subroutine
            end interface
        end subroutine
    end interface
end module
subroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)
    implicit none
    real, intent(inout) :: y(:)
    real, intent(in) :: t0,t1,eps,h0,hmin
    real :: dy(size(y)), scale(size(y))
    real :: t,h,used,next
    interface
        subroutine slope(t,y,dy)
            implicit none
            real, intent(in) :: t
            real, intent(in) :: y(:)
            real, intent(out) :: dy(:)
        end subroutine
        !BL
        subroutine step(y,dy,t,h,eps,scale,used,next,slope)
            implicit none
            real, intent(inout) :: y(:)
            real, intent(in) :: dy(:)
            real, intent(inout) :: t
            real, intent(in) :: h,eps
            real, intent(in) :: scale(:)
            real, intent(out) :: used,next
            interface
                subroutine slope(t,y,dy)
                    implicit none
                    real, intent(in) :: t
                    real, intent(in) :: y(:)
                    real, intent(out) :: dy(:)
                end subroutine
            end interface
        end subroutine
    end interface
    t=t0
    h=t1-t0
    call slope(t,y,dy)
    scale=1.0
    call step(y,dy,t,h,eps,scale,used,next,slope)
end subroutine
subroutine step(y,dy,t,h,eps,scale,used,next,slope)
    implicit none
    real, intent(inout) :: y(:)
    real, intent(in) :: dy(:)
    real, intent(inout) :: t
    real, intent(in) :: h,eps
    real, intent(in) :: scale(:)
    real, intent(out) :: used,next
    real :: update(size(y))
    interface
        subroutine slope(t,y,dy)
            implicit none
            real, intent(in) :: t
            real, intent(in) :: y(:)
            real, intent(out) :: dy(:)
        end subroutine
    end interface
    call slope(t,y,update)
    y=y+h*update
    t=t+h
    used=h
    next=h
end subroutine
! Authored probe; build privately with the user's integrator, stepper and
! their dependencies. It isolates local callback binding from saved paths.
module analytic_scope_api
    implicit none
contains
    real function run_scoped(x)
        real, intent(in) :: x(:)
        interface
            function endpoint(x)
                implicit none
                real, intent(in) :: x(:)
                real :: endpoint(size(x))
            end function
        end interface
        run_scoped=sum(endpoint(x))
    end function
end module

function endpoint(x)
    use kernels, only: integrate,step
    implicit none
    real, intent(in) :: x(:)
    real :: endpoint(size(x))
    real :: work(size(x))
    interface
        subroutine constant_slope(t,v,d)
            implicit none
            real, intent(in) :: t
            real, intent(in) :: v(:)
            real, intent(out) :: d(:)
        end subroutine
    end interface
    work=x
    call integrate(work,0.0,2.0,1.0e-6,0.1,0.0,constant_slope,step)
    endpoint=work
end function

subroutine constant_slope(t,x,y)
    implicit none
    real, intent(in) :: t
    real, intent(in) :: x(:)
    real, intent(out) :: y(:)
    y=2.0
end subroutine

program scoped_ode_analytic
    use analytic_scope_api, only: run_scoped
    implicit none
    real :: x(3),total
    x=[1.0,2.0,3.0]
    total=run_scoped(x)
    print '(f8.2)',total
end program
