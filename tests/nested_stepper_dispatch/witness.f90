module step_kinds
    implicit none
    integer, parameter :: rp=kind(1.0)
end module

subroutine relay_step(y, x, derivs, run_step)
    use step_kinds
    implicit none
    real(rp), intent(inout) :: y(:)
    real(rp), intent(inout) :: x
    interface
        subroutine derivs(x, y, dydx)
            use step_kinds
            implicit none
            real(rp), intent(in) :: x
            real(rp), intent(in) :: y(:)
            real(rp), intent(out) :: dydx(:)
        end subroutine
        subroutine run_step(y, dydx, x, htry, eps, scale, hdid, hnext, derivs)
            use step_kinds
            implicit none
            real(rp), intent(inout) :: y(:)
            real(rp), intent(inout) :: x
            real(rp), intent(in) :: dydx(:)
            real(rp), intent(in) :: htry
            real(rp), intent(in) :: eps
            real(rp), intent(in) :: scale(:)
            real(rp), intent(out) :: hdid
            real(rp), intent(out) :: hnext
            interface
                subroutine derivs(x, y, dydx)
                    use step_kinds
                    implicit none
                    real(rp), intent(in) :: x
                    real(rp), intent(in) :: y(:)
                    real(rp), intent(out) :: dydx(:)
                end subroutine
            end interface
        end subroutine
    end interface
    real(rp) :: slope(size(y)), scale(size(y)), hdid, hnext
    call derivs(x,y,slope)
    scale=1.0_rp
    call run_step(y,slope,x,0.25_rp,0.001_rp,scale,hdid,hnext,derivs)
    if (hdid/=0.25_rp .or. hnext/=0.5_rp) error stop 1
end subroutine

subroutine fixed_step(y, dydx, x, htry, eps, scale, hdid, hnext, derivs)
    use step_kinds
    implicit none
    real(rp), intent(inout) :: y(:)
    real(rp), intent(inout) :: x
    real(rp), intent(in) :: dydx(:)
    real(rp), intent(in) :: htry
    real(rp), intent(in) :: eps
    real(rp), intent(in) :: scale(:)
    real(rp), intent(out) :: hdid
    real(rp), intent(out) :: hnext
    interface
        subroutine derivs(x, y, dydx)
            use step_kinds
            implicit none
            real(rp), intent(in) :: x
            real(rp), intent(in) :: y(:)
            real(rp), intent(out) :: dydx(:)
        end subroutine
    end interface
    real(rp) :: second_slope(size(y))
    call derivs(x,y,second_slope)
    y(:)=y(:)+0.5_rp*htry*(dydx(:)+second_slope(:))*scale(:)
    hdid=htry
    hnext=2.0_rp*htry
    x=x+hdid
end subroutine

subroutine slopes(x,y,dydx)
    use step_kinds
    implicit none
    real(rp), intent(in) :: x
    real(rp), intent(in) :: y(:)
    real(rp), intent(out) :: dydx(:)
    dydx(1)=2.0_rp
    dydx(2)=-4.0_rp
end subroutine

module step_interfaces
  implicit none
  interface
        subroutine fixed_step(y, dydx, x, htry, eps, scale, hdid, hnext, derivs)
            use step_kinds
            implicit none
            real(rp), intent(inout) :: y(:)
            real(rp), intent(inout) :: x
            real(rp), intent(in) :: dydx(:)
            real(rp), intent(in) :: htry
            real(rp), intent(in) :: eps
            real(rp), intent(in) :: scale(:)
            real(rp), intent(out) :: hdid
            real(rp), intent(out) :: hnext
            interface
                subroutine derivs(x, y, dydx)
                    use step_kinds
                    implicit none
                    real(rp), intent(in) :: x
                    real(rp), intent(in) :: y(:)
                    real(rp), intent(out) :: dydx(:)
                end subroutine
            end interface
        end subroutine
        subroutine relay_step(y, x, derivs, run_step)
            use step_kinds
            implicit none
            real(rp), intent(inout) :: y(:)
            real(rp), intent(inout) :: x
            interface
                subroutine derivs(x, y, dydx)
                    use step_kinds
                    implicit none
                    real(rp), intent(in) :: x
                    real(rp), intent(in) :: y(:)
                    real(rp), intent(out) :: dydx(:)
                end subroutine
                subroutine run_step(y, dydx, x, htry, eps, scale, hdid, hnext, derivs)
                    use step_kinds
                    implicit none
                    real(rp), intent(inout) :: y(:)
                    real(rp), intent(inout) :: x
                    real(rp), intent(in) :: dydx(:)
                    real(rp), intent(in) :: htry
                    real(rp), intent(in) :: eps
                    real(rp), intent(in) :: scale(:)
                    real(rp), intent(out) :: hdid
                    real(rp), intent(out) :: hnext
                    interface
                        subroutine derivs(x, y, dydx)
                            use step_kinds
                            implicit none
                            real(rp), intent(in) :: x
                            real(rp), intent(in) :: y(:)
                            real(rp), intent(out) :: dydx(:)
                        end subroutine
                    end interface
                end subroutine
            end interface
        end subroutine
    end interface
end module

program verify_nested_stepper
    use step_kinds
    use step_interfaces
    implicit none
    interface
        subroutine slopes(x,y,dydx)
            use step_kinds
            implicit none
            real(rp), intent(in) :: x
            real(rp), intent(in) :: y(:)
            real(rp), intent(out) :: dydx(:)
        end subroutine
    end interface
    real(rp) :: y(2), x
    y(1)=1.0_rp; y(2)=-2.0_rp; x=0
    call relay_step(y,x,slopes,fixed_step)
    print '(3f8.3)', x,y
    call relay_step(y,x,slopes,fixed_step)
    print '(3f8.3)', x,y
end program
