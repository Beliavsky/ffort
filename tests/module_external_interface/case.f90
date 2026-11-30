module kinds
    implicit none
    integer, parameter :: sp = kind(1.0)
end module kinds
module interfaces
    interface
        subroutine values(x,a,b,c,d)
            use kinds
            real(sp), intent(in) :: x
            real(sp), intent(out) :: a,b,c,d
        end subroutine values
    end interface
end module interfaces

program demo
    use interfaces, only: values
    implicit none
    real :: a,b,c,d
    call values(d=d,b=b,a=a,x=3.0,c=c)
    print '(4f7.2)', a,b,c,d
end program demo

subroutine values(x,a,b,c,d)
    implicit none
    real, intent(in) :: x
    real, intent(out) :: a,b,c,d
    a=x
    b=x+1
    c=x+2
    d=x+3
end subroutine values
