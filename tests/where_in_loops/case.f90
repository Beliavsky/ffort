module demo_mask
    implicit none
contains
    subroutine fill(v)
        integer, dimension(:), intent(out) :: v
        logical :: use_mask(3)
        integer :: k
        v=[1,2,3]
        use_mask=[.true.,.false.,.true.]
        do k=1,2
            where (use_mask)
                v=v+1
            elsewhere
                v=v-1
            end where
        end do
        k=0
        do while (k<1)
            where (use_mask)
                v=v+2
            end where
            k=k+1
        end do
    end subroutine
end module

program run
    use demo_mask, only: fill
    implicit none
    integer :: out(3)
    call fill(out)
    print '(3i3)', out
end program
