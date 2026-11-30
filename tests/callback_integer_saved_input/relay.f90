module fixture_kinds
    implicit none
    integer, parameter :: rp=kind(1.0)
end module

module fixture_prototypes
    implicit none
    interface
        subroutine stepping(x,y,n,z,rhs)
            use fixture_kinds
            implicit none
            real(rp), intent(in) :: x
            real(rp), intent(in) :: y(:)
            integer, intent(in) :: n
            real(rp), intent(out) :: z(:)
            interface
                subroutine rhs(t,u,du)
                    use fixture_kinds
                    implicit none
                    real(rp), intent(in) :: t
                    real(rp), intent(in) :: u(:)
                    real(rp), intent(out) :: du(:)
                end subroutine
            end interface
        end subroutine
        subroutine stage_value(x,y,z,slot,rhs)
            use fixture_kinds
            implicit none
            real(rp), intent(in) :: x
            real(rp), intent(in) :: y(:)
            real(rp), intent(out) :: z(:)
            integer, intent(in) :: slot
            interface
                subroutine rhs(t,u,du)
                    use fixture_kinds
                    implicit none
                    real(rp), intent(in) :: t
                    real(rp), intent(in) :: u(:)
                    real(rp), intent(out) :: du(:)
                end subroutine
            end interface
        end subroutine
    end interface
end module fixture_prototypes

subroutine stepping(x,y,n,z,rhs)
    use fixture_kinds
    implicit none
    real(rp), intent(in) :: x
    real(rp), intent(in) :: y(:)
    integer, intent(in) :: n
    real(rp), intent(out) :: z(:)
    interface
        subroutine rhs(t,u,du)
            use fixture_kinds
            implicit none
            real(rp), intent(in) :: t
            real(rp), intent(in) :: u(:)
            real(rp), intent(out) :: du(:)
        end subroutine
    end interface
    real(rp) :: temp(size(y))
    call rhs(x,y,temp)
    z(:)=temp(:)*real(n,rp)
end subroutine stepping

subroutine stage_value(x,y,z,slot,rhs)
    use fixture_kinds
    use fixture_prototypes, only: stepping
    implicit none
    real(rp), intent(in) :: x
    real(rp), intent(in) :: y(:)
    real(rp), intent(out) :: z(:)
    integer, intent(in) :: slot
    interface
        subroutine rhs(t,u,du)
            use fixture_kinds
            implicit none
            real(rp), intent(in) :: t
            real(rp), intent(in) :: u(:)
            real(rp), intent(out) :: du(:)
        end subroutine
    end interface
    integer, save :: weights(3)=[2,3,7]
    call stepping(x,y,weights(slot),z,rhs)
end subroutine stage_value

subroutine double_data(t,u,du)
    use fixture_kinds
    implicit none
    real(rp), intent(in) :: t
    real(rp), intent(in) :: u(:)
    real(rp), intent(out) :: du(:)
    du=2.0_rp*u+t
end subroutine double_data

program verify_saved_integer_input
    use fixture_kinds
    use fixture_prototypes, only: stage_value
    implicit none
    interface
        subroutine double_data(t,u,du)
            use fixture_kinds
            implicit none
            real(rp), intent(in) :: t
            real(rp), intent(in) :: u(:)
            real(rp), intent(out) :: du(:)
        end subroutine
    end interface
    real(rp) :: y(2), z(2), x
    x=2.0_rp
    y=[1.0_rp,3.0_rp]
    call stage_value(x,y,z,2,double_data)
    print '(2f8.2)', z
end program verify_saved_integer_input
