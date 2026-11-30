module tables
    implicit none
contains
    subroutine pick(n,x)
        integer, intent(in) :: n
        real, intent(out) :: x
        real, allocatable, save :: cache(:,:)
        integer :: j
        if (allocated(cache)) then
            if (size(cache,1)==n) then
                x=sum(cache(:,2))
                cache(:,2)=cache(:,2)+1.0
                return
            end if
            deallocate(cache)
        end if
        allocate(cache(0:n-1,1:2))
        do j=0,n-1
            cache(j,1)=real(j)
            cache(j,2)=2.0*real(j)
        end do
        x=sum(cache)
    end subroutine
end module

program saved_table
    use tables
    implicit none
    real :: x
    call pick(4,x)
    print '(i4)',int(x)
    call pick(4,x)
    print '(i4)',int(x)
    call pick(4,x)
    print '(i4)',int(x)
    call pick(0,x)
    print '(i4)',int(x)
    call pick(0,x)
    print '(i4)',int(x)
    call pick(2,x)
    print '(i4)',int(x)
end program
