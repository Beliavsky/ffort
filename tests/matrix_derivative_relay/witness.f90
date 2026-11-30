module bridges
    implicit none
    interface
        subroutine advance(y,v,w,m,t,h,n,b,rhs)
            implicit none
            real, intent(in) :: y(:), v(:), w(:), m(:,:), t,h
            integer, intent(in) :: n
            real, intent(out) :: b(:)
            interface
                subroutine rhs(t,state,slope)
                    implicit none
                    real, intent(in) :: t, state(:)
                    real, intent(out) :: slope(:)
                end subroutine
            end interface
        end subroutine
    end interface
end module

subroutine advance(y,v,w,m,t,h,n,b,rhs)
    implicit none
    real, intent(in) :: y(:), v(:), w(:), m(:,:), t,h
    integer, intent(in) :: n
    real, intent(out) :: b(:)
    interface
        subroutine rhs(t,state,slope)
            implicit none
            real, intent(in) :: t, state(:)
            real, intent(out) :: slope(:)
        end subroutine
    end interface
    real :: temp(size(y))
    integer :: i
    call rhs(t,y,temp)
    do i=1,n
        b(i)=m(i,i)*temp(i)+v(i)+h*w(i)
    end do
end subroutine

program witness
    use bridges, only: advance
    implicit none
    interface
        subroutine slopes(t,state,slope)
            implicit none
            real, intent(in) :: t, state(:)
            real, intent(out) :: slope(:)
        end subroutine
    end interface
    real :: y(2), v(2), w(2), m(2,2), b(2)
    y=[1.0,3.0]
    v=1.0
    w=2.0
    m=reshape([2.0,0.0,0.0,3.0],[2,2])
    call advance(y,v,w,m,0.0,0.5,2,b,slopes)
    print '(2f8.2)', b
end program

subroutine slopes(t,state,slope)
    implicit none
    real, intent(in) :: t, state(:)
    real, intent(out) :: slope(:)
    slope=state+t
end subroutine
