module local_path
    implicit none
    real, pointer :: xp(:) => null()
    real, pointer :: yp(:,:) => null()
end module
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
! Authored test; run with the user's private ODE toolkit. The saved path
! is explicitly initialized in the opt-in reference fixture.
module scoped_shooting_probe_state
    implicit none
    integer :: tail_adjust=1, parity=3
    real :: tbegin=0.0,tend=2.0,gain=1.0
end module

module scoped_shooting_probe_api
    implicit none
contains
    real function residual_total(x)
        real, intent(in) :: x(:)
        interface
            function residual_vector(x)
                implicit none
                real, intent(in) :: x(:)
                real :: residual_vector(size(x))
            end function
        end interface
        residual_total=sum(residual_vector(x))
    end function
end module

function residual_vector(x)
    use kernels, only: integrate,step
    use local_path, only: xp,yp
    use scoped_shooting_probe_state, only: tail_adjust,tbegin,tend
    implicit none
    real, intent(in) :: x(:)
    real :: residual_vector(size(x))
    real :: work(size(x)),left_score(size(x)),right_score(size(x))
    real :: step_size,hfloor
    interface
        subroutine seed_left(t,v,d)
            implicit none
            real, intent(in) :: t,v(:)
            real, intent(out) :: d(:)
        end subroutine
        subroutine seed_right(t,v,d)
            implicit none
            real, intent(in) :: t,v(:)
            real, intent(out) :: d(:)
        end subroutine
        subroutine collect(t,v,d)
            implicit none
            real, intent(in) :: t,v(:)
            real, intent(out) :: d(:)
        end subroutine
        subroutine flat_slope(t,v,d)
            implicit none
            real, intent(in) :: t,v(:)
            real, intent(out) :: d(:)
        end subroutine
    end interface
    step_size=(tend-tbegin)/10.0
    hfloor=0.0
    call seed_left(tbegin,x,work)
    if (associated(xp)) deallocate(xp,yp)
    call integrate(work,tbegin,tend,1.0e-6,step_size,hfloor,flat_slope,step)
    call collect(tend,work,left_score)
    call seed_right(tbegin,x(tail_adjust+1:),work)
    call integrate(work,tbegin,tend,1.0e-6,step_size,hfloor,flat_slope,step)
    call collect(tend,work,right_score)
    residual_vector(:)=left_score(:)-right_score(:)
end function

subroutine seed_left(t,v,d)
    use scoped_shooting_probe_state, only: gain,parity
    implicit none
    real, intent(in) :: t,v(:)
    real, intent(out) :: d(:)
    real :: offset
    d(3)=v(1)+t
    offset=merge(gain,-gain,mod(parity,2)==0)
    d(1)=d(3)+v(2)*offset
    d(2)=d(1)+v(3)
end subroutine

subroutine seed_right(t,v,d)
    implicit none
    real, intent(in) :: t,v(:)
    real, intent(out) :: d(:)
    d(1)=v(1)
    d(3)=v(2)
    d(2)=d(1)+d(3)
end subroutine

subroutine collect(t,v,d)
    implicit none
    real, intent(in) :: t,v(:)
    real, intent(out) :: d(:)
    d(1:3)=v(1:3)
end subroutine

subroutine flat_slope(t,v,d)
    implicit none
    real, intent(in) :: t,v(:)
    real, intent(out) :: d(:)
    d=2.0
end subroutine

program shoot_three
    use scoped_shooting_probe_api, only: residual_total
    implicit none
    real :: x(3), total
    x=[1.0,2.0,3.0]
    total=residual_total(x)
    print '(f8.2)',total
end program
