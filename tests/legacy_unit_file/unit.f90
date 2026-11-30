program test_file
    implicit none
    integer :: chosen
    real(8) :: x(4)
    x=[1.25d0,-2d0,3.5d0,99d0]
    open(unit=1,file='taken.txt',status='replace')
    call find_opening(chosen)
    if(chosen/=2) stop 1
    call emit_numbers(3,x,'values.txt')
    if(x(4)/=99d0) stop 2
    call emit_numbers(0,x,'empty.txt')
    close(unit=1,status='delete')
    call find_opening(chosen)
    if(chosen/=1) stop 3
    print *,chosen
end program

subroutine emit_numbers(n,x,path)
    implicit none
    integer :: n
    real(8) :: x(n)
    character(len=*) :: path
    integer :: unit,i
    call find_opening(unit)
    open(unit=unit,file=path,status='replace')
    do i=1,n
        write(unit,'(2x,g16.8)') x(i)
    end do
    close(unit=unit)
end subroutine

subroutine find_opening(found)
    implicit none
    integer :: found,slot,status
    logical :: busy
    found=0
    do slot=1,99
        if(slot/=5.and.slot/=6.and.slot/=9) then
            inquire(unit=slot,opened=busy,iostat=status)
            if(status==0.and..not.busy) then
                found=slot
                return
            end if
        end if
    end do
end subroutine
