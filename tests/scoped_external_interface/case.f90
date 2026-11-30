module arithmetic_api
    implicit none
    interface
        subroutine offset(a,b)
            integer, intent(in) :: a
            integer, intent(out) :: b
        end subroutine
    end interface
end module
subroutine offset(a,b)
    implicit none
    integer, intent(in) :: a
    integer, intent(out) :: b
    b=a+7
end subroutine
subroutine caller(x,y)
    use arithmetic_api, only: offset
    implicit none
    integer, intent(in) :: x
    integer, intent(out) :: y
    call offset(b=y,a=x)
end subroutine
program demo
    implicit none
    integer :: result
    call caller(5,result)
    print '(i0)', result
end program
