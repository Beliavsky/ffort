module publisher
    implicit none
    interface
        subroutine axes(n, px, py)
            integer, intent(in) :: n
            real, pointer, dimension(:) :: px, py
        end subroutine
    end interface
end module

program witness
    use publisher, only: axes
    implicit none
    real, pointer, dimension(:) :: a, b
    call axes(2,a,b)
    print '(4f10.2)', a,b
    call axes(3,a,b)
    print '(6f10.2)', a,b
    deallocate(a,b)
end program

subroutine axes(n,px,py)
    implicit none
    integer, intent(in) :: n
    real, pointer, dimension(:) :: px, py
    logical, save :: first = .true.
    integer :: i
    real :: previous
    previous = 0.0
    if (first) then
        nullify(px,py)
        first = .false.
    else
        if (associated(px) .and. associated(py)) previous = px(1)-py(1)
        if (associated(px)) deallocate(px)
        if (associated(py)) deallocate(py)
    end if
    allocate(px(n),py(n))
    do i=1,n
        px(i)=real(i)+previous
        py(i)=-real(i)-previous
    end do
end subroutine
