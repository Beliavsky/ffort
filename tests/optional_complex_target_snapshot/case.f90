module workspace_api
    implicit none
contains
    subroutine transform(data,mode,work)
        real(8), intent(inout) :: data(:)
        integer, intent(in) :: mode
        complex(8), optional, target, intent(inout) :: work(:)
        complex(8), pointer :: view(:)
        integer :: n
        n=size(data)
        if (present(work)) then
            if (size(work)/=n) error stop 1
            view=>work
            if (.not.associated(view)) error stop 2
            if (mode==1) then
                view=cmplx(data,-data,kind=8)
            else
                data=real(view,8)
            end if
        else
            allocate(view(n))
            view=cmplx(data,0.0_8,kind=8)
            data=real(view,8)*2.0_8
            deallocate(view)
        end if
    end subroutine
end module

program probe
    use workspace_api
    implicit none
    real(8) :: forward(4), inverse(4), empty(0)
    complex(8) :: work(4), zero(0)
    forward=[1.0_8,2.0_8,3.0_8,4.0_8]
    call transform(forward,1,work)
    ! The ordinary actuals are not TARGET. The inputs not needed by each
    ! branch have never been defined.
    if(any(real(work,8)/=forward)) error stop 3
    call transform(inverse,-1,work)
    if(any(forward/=inverse)) error stop 4
    call transform(inverse,0)
    if(any(inverse/=2.0_8*forward)) error stop 5
    call transform(empty,1,zero)
    print '(i4)',int(sum(inverse))
end program
