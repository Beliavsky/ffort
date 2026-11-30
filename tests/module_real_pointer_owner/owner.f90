module sample_workspace
    implicit none
    real, pointer :: coordinates(:)
    real, pointer :: values(:,:)
contains
    subroutine prepare(n, m)
        integer, intent(in) :: n
        integer, intent(in) :: m
        nullify(coordinates, values)
        allocate(coordinates(n))
        allocate(values(m,n))
        coordinates=0.0
        values=0.0
        coordinates(n)=2.0
        values(m,n)=3.0
    end subroutine
    subroutine clear()
        deallocate(coordinates)
        deallocate(values)
    end subroutine
end module
program witness
    use sample_workspace, only: prepare, clear, coordinates, values
    implicit none
    call prepare(2,3)
    print '(2f8.3)', coordinates(2),values(3,2)
    call clear()
    call prepare(3,2)
    print '(2f8.3)', coordinates(3),values(2,3)
    call clear()
end program
