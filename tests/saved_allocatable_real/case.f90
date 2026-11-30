module store
    implicit none
contains
    subroutine sample(n, result)
        integer, intent(in) :: n
        real(8), intent(out) :: result
        real(8), allocatable, save :: cache(:)
        integer, save :: previous = -1
        if (.not. allocated(cache)) then
            if (previous /= -1) stop 1
        else
            if (size(cache) /= previous) stop 2
        end if
        if (n < 0) then
            deallocate(cache)
            previous = -1
            result = -1.0_8
        else if (n == previous) then
            result = sum(cache)
            cache = cache + 1.0_8
        else
            if (allocated(cache)) deallocate(cache)
            allocate(cache(-1:n-2))
            if (n > 0) then
                if (lbound(cache,1) /= -1) stop 3
            end if
            cache = 2.0_8
            previous = n
            result = sum(cache)
        end if
    end subroutine
end module

program test_saved_allocatable
    use store, only: sample
    implicit none
    real(8) :: x
    call sample(3,x)
    print *, int(x)
    call sample(3,x)
    print *, int(x)
    call sample(3,x)
    print *, int(x)
    call sample(0,x)
    print *, int(x)
    call sample(0,x)
    print *, int(x)
    call sample(-1,x)
    print *, int(x)
    call sample(2,x)
    print *, int(x)
end program
