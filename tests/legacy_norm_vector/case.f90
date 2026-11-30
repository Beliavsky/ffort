subroutine scale_norm(n,x)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: d
    d=sqrt(sum(x(1:n)**2))
    if(d/=0d0) x(1:n)=x(1:n)/d
end
subroutine scale_total(n,x)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: d
    d=sum(x(1:n))
    if (d==0d0) then
        write (*,'(a)') 'zero sum'
        stop 1
    end if
    x(1:n)=x(1:n)/d
end
program verify
    implicit none
    real(8) :: x(4)
    x=[3d0,4d0,0d0,42d0]
    call scale_norm(3,x)
    write(*,'(4f9.4)') x
    x(1:3)=0d0
    call scale_norm(3,x)
    call scale_norm(0,x)
    write(*,'(4f9.4)') x
    x(1:3)=[-2d0,3d0,4d0]
    call scale_total(3,x)
    write(*,'(4f9.4)') x
end program
