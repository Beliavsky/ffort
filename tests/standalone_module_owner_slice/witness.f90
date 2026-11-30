module saved_vectors
    implicit none
    private
    public :: ready, initialize, saved, update
    integer :: ready = 0
    integer, pointer, save :: saved(:)
    interface update
        module procedure update_scalar, update_vectors
    end interface
contains
    subroutine initialize()
        allocate(saved(-1:4))
        saved = [10,20,30,40,50,60]
        ready = 1
    end subroutine
    subroutine update_scalar(a,b)
        integer, intent(inout) :: a,b
        a=a+1
        b=b+a
    end subroutine
    subroutine update_vectors(a,b)
        integer, intent(inout) :: a(:),b(:)
        a=a+1
        b=b+a
    end subroutine
end module

subroutine caller(n, total)
    use saved_vectors, only: ready, initialize, saved, update
    implicit none
    integer, intent(in) :: n
    integer, intent(out) :: total
    integer :: work(2)
    if (ready==0) call initialize()
    work=[3,5]
    call update(work,saved(1:n))
    total=sum(work)
end subroutine

program test_section
    use saved_vectors, only: saved
    implicit none
    integer :: k, total
    k=2
    call caller(k,total)
    print '(7(i0,1x))',total,saved
end program
