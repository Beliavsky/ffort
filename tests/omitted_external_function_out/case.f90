module interfaces
    implicit none
    interface calc
        function scalar(n,out)
            real, intent(in) :: n
            real, optional, intent(out) :: out
            real :: scalar
        end function
        function vector(n,out)
            real, intent(in) :: n(:)
            real, intent(out), optional :: out(:)
            real :: vector(size(n))
        end function
    end interface
end module
program witness
    use interfaces, only: calc
    implicit none
    real :: a(2),b(2)
    a=[2.,3.]
    if (calc(n=4.)/=12.) error stop 1
    b=calc(a)
    if (any(b/=[8.,12.])) error stop 2
    print '(2f6.1)',b
end program
function scalar(n,out)
    implicit none
    real, intent(in) :: n
    real, intent(out), optional :: out
    real :: scalar
    if (present(out)) out=n
    scalar=3.*n
end function
function vector(n,out)
    implicit none
    real, intent(in) :: n(:)
    real, optional, intent(out) :: out(:)
    real :: vector(size(n))
    if (present(out)) out=n
    vector=4.*n
end function
