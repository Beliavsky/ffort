module adapters
    implicit none
    interface
        subroutine sample(t,y,b,rhs)
            implicit none
            real, intent(in) :: t,y(:)
            real, intent(out) :: b(:)
            interface
                subroutine rhs(t,y,b)
                    implicit none
                    real, intent(in) :: t,y(:)
                    real, intent(out) :: b(:)
                end subroutine
            end interface
        end subroutine
    end interface
end module

subroutine sample(t,y,b,rhs)
    implicit none
    real, intent(in) :: t,y(:)
    real, intent(out) :: b(:)
    interface
        subroutine rhs(t,y,b)
            implicit none
            real, intent(in) :: t,y(:)
            real, intent(out) :: b(:)
        end subroutine
        subroutine gradients(t,y,dt,jac)
            implicit none
            real, intent(in) :: t,y(:)
            real, intent(out) :: dt(:),jac(:,:)
        end subroutine
    end interface
    real :: dt(size(y)), jac(size(y),size(y)), slopes(size(y))
    integer :: i
    call gradients(t,y,dt,jac)
    call rhs(t,y,slopes)
    do i=1,size(y)
        b(i)=dt(i)+jac(i,i)*slopes(i)
    end do
end subroutine

program witness
    use adapters
    implicit none
    interface
        subroutine rate(t,y,b)
            implicit none
            real, intent(in) :: t,y(:)
            real, intent(out) :: b(:)
        end subroutine
    end interface
    real :: y(2),b(2)
    y=[1.0,3.0]
    call sample(0.5,y,b,rate)
    print '(2f8.2)', b
end program

subroutine rate(t,y,b)
    implicit none
    real, intent(in) :: t,y(:)
    real, intent(out) :: b(:)
    b=y+1.0
end subroutine

subroutine gradients(t,state,c,m)
    implicit none
    real, intent(in) :: t,state(:)
    real, intent(out) :: c(:),m(:,:)
    c=0.5
    m(1,1)=1.0
    m(1,2)=0.0
    m(2,1)=0.0
    m(2,2)=2.0
end subroutine
