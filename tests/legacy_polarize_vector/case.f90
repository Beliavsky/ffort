subroutine split_direction(n,a,d,crosswise,along)
    implicit none
    integer :: n
    real(8) :: a(n),d(n),crosswise(n),along(n)
    real(8) :: norm,scale
    norm=sqrt(sum(d(1:n)**2))
    if (norm==0d0) then
        crosswise(1:n)=a(1:n)
        along(1:n)=0d0
        return
    end if
    scale=dot_product(a(1:n),d(1:n))/norm
    along(1:n)=scale*d(1:n)/norm
    crosswise(1:n)=a(1:n)-along(1:n)
end
program verify
    implicit none
    real(8) :: a(4),d(4),crosswise(4),along(4)
    a=[3d0,4d0,5d0,91d0]
    d=[2d0,0d0,0d0,92d0]
    crosswise=-33d0
    along=-44d0
    call split_direction(3,a,d,crosswise,along)
    write(*,'(4f8.2)') crosswise,along
    d(1:3)=0d0
    call split_direction(3,a,d,crosswise,along)
    write(*,'(4f8.2)') crosswise,along
    call split_direction(0,a,d,crosswise,along)
    write(*,'(4f8.2)') a,d,crosswise,along
end program
