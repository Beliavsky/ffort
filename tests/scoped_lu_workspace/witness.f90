module kernels
    implicit none
    interface
        subroutine factor(a,p,sign_det)
            implicit none
            real, intent(inout) :: a(:,:)
            integer, intent(out) :: p(:)
            real, intent(out) :: sign_det
        end subroutine
        subroutine apply(a,p,b)
            implicit none
            real, intent(in) :: a(:,:)
            integer, intent(in) :: p(:)
            real, intent(inout) :: b(:)
        end subroutine
    end interface
end module

subroutine factor(a,p,sign_det)
    implicit none
    real, intent(inout) :: a(:,:)
    integer, intent(out) :: p(:)
    real, intent(out) :: sign_det
    integer :: i
    sign_det=1.0
    do i=1,size(p)
        a(i,i)=a(i,i)+i
        p(i)=size(p)-i+1
    end do
end subroutine

subroutine apply(a,p,b)
    implicit none
    real, intent(in) :: a(:,:)
    integer, intent(in) :: p(:)
    real, intent(inout) :: b(:)
    integer :: i
    do i=1,size(p)
        b(i)=b(i)+a(p(i),p(i))
    end do
end subroutine

subroutine solve(n)
    use kernels, only: factor, apply
    implicit none
    integer, intent(in) :: n
    real :: a(n,n), b(n), sign_det
    integer :: p(n)
    a=1.0
    b=2.0
    call factor(a,p,sign_det)
    call apply(a,p,b)
    print '(4f8.2)', sign_det,b
end subroutine

program witness
    implicit none
    call solve(2)
    call solve(3)
end program
