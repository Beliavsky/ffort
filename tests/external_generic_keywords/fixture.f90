module declarations
    implicit none
    interface
        subroutine relay(data, answer)
            real, intent(inout), dimension(:) :: data
            integer, intent(out), dimension(:) :: answer
        end subroutine
    end interface
    interface remap
        subroutine real_remap(data, position)
            real, intent(in), dimension(:) :: data
            integer, intent(out), dimension(:) :: position
        end subroutine
        subroutine integer_remap(idata, position)
            integer, intent(in), dimension(:) :: idata
            integer, intent(out), dimension(:) :: position
        end subroutine
    end interface
end module

program witness
    use declarations, only: remap, relay
    implicit none
    real :: a(3)
    integer :: b(3), indices(3)
    a=[5.,0.,2.]
    b=[8,3,7]
    call remap(a,indices)
    print '(3i4)',indices
    call remap(b,indices)
    print '(3i4)',indices
    call remap(position=indices,data=a)
    print '(3i4)',indices
    call remap(idata=b,position=indices)
    print '(3i4)',indices
    call relay(a,b)
    print '(3i4)',b
end program

subroutine relay(data, answer)
    use declarations, only: remap
    implicit none
    real, intent(inout), dimension(:) :: data
    integer, intent(out), dimension(:) :: answer
    integer :: buffer(size(data))
    call remap(position=buffer, data=data)
    answer=buffer
end subroutine

subroutine real_remap(data,position)
    implicit none
    real, intent(in), dimension(:) :: data
    integer, intent(out), dimension(:) :: position
    position = int(data) + 1
end subroutine

subroutine integer_remap(idata,position)
    implicit none
    integer, intent(in), dimension(:) :: idata
    integer, intent(out), dimension(:) :: position
    position = idata - 1
end subroutine
