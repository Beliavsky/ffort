module api
    implicit none
    interface
        subroutine objectives(x, f, a, b)
            implicit none
            real, intent(in) :: x(:)
            interface
                function f(x)
                    implicit none
                    real, intent(in) :: x(:)
                    real :: f
                end function
            end interface
            real, intent(out) :: a,b
        end subroutine
    end interface
end module

program witness
    use api, only: objectives
    implicit none
    interface
        function score(x)
            implicit none
            real, intent(in) :: x(:)
            real :: score
        end function
    end interface
    real :: x(3),a,b
    x=[2.0,5.0,11.0]
    call objectives(x,score,a,b)
    print '(2f9.2)', a,b
end program

subroutine objectives(x,f,a,b)
    implicit none
    real, intent(in) :: x(:)
    interface
        function f(x)
            implicit none
            real, intent(in) :: x(:)
            real :: f
        end function
    end interface
    real, intent(out) :: a,b
    call work()
contains
    subroutine work()
        real :: buffer(size(x))
        buffer=x
        a=f(buffer)
        b=f(x(:0))
    end subroutine
end subroutine

function score(x)
    implicit none
    real, intent(in) :: x(:)
    real :: score
    score=sum((x-1.0)*(x-1.0))
end function
