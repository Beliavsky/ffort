subroutine print_readonly(n,a,label)
    implicit none
    integer :: n,i
    real(8) :: a(n)
    character(*) :: label
    write(*,'(a)') trim(label)
    do i=1,n
        write(*,'(i2,1x,g18.10)') i,a(i)
    end do
end
program verify
    implicit none
    real(8) :: a(4)
    a=[1d0,-2d0,3.25d0,99d0]
    call print_readonly(3,a,'numbers  ')
    call print_readonly(0,a,'empty')
    write(*,'(4f8.2)') a
end program
