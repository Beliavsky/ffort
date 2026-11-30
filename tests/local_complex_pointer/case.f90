module buffers
    implicit none
contains
    subroutine fill(n,result)
        integer,intent(in)::n
        integer,intent(out)::result
        complex(8), pointer :: work(:)
        integer :: j
        allocate(work(-1:n-2))
        if (.not.associated(work)) error stop 1
        if (size(work)/=n) error stop 2
        if (n>0) then
            if (lbound(work,1)/=-1) error stop 3
        end if
        work=cmplx(1.0_8,-2.0_8,kind=8)
        do j=-1,n-2
            work(j)=work(j)+cmplx(real(j,8),2.0_8,kind=8)
        end do
        result=int(sum(real(work)))
        deallocate(work)
        if (associated(work)) error stop 4
        allocate(work(2))
        work=cmplx(2.0_8,3.0_8,kind=8)
        result=result+int(sum(aimag(work(2:1:-1))))
        deallocate(work)
    end subroutine
end module

program test_work
    use buffers, only: fill
    implicit none
    integer :: result
    call fill(4,result)
    print '(i4)',result
    call fill(0,result)
    print '(i4)',result
end program
