subroutine round_prefix(n,x)
    implicit none
    integer :: n
    real(8) :: x(n)
    x(1:n)=nint(real(x(1:n),kind=8))
end
program verify
    implicit none
    real(8) :: x(8)
    x=[-2.5d0,-1.49d0,-0.5d0,0.49d0,0.5d0,1.51d0,2.5d0,88.6d0]
    call round_prefix(7,x)
    write(*,'(8f7.2)') x
    call round_prefix(0,x)
    write(*,'(8f7.2)') x
end program
