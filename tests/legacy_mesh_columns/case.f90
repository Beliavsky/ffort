subroutine fill_grid(nx,ny,x,y,xgrid,ygrid)
    implicit none
    integer :: nx,ny
    real(8) :: x(nx),y(ny)
    real(8) :: xgrid(nx,ny),ygrid(nx,ny)
    integer :: j
    do j=1,ny
        xgrid(1:nx,j)=x(1:nx)
    end do
    do j=1,ny
        ygrid(1:nx,j)=y(j)
    end do
end
program verify
    implicit none
    real(8) :: x(3),y(2),gx(3,3),gy(3,3)
    x=[-2d0,0d0,3d0]
    y=[17d0,25d0]
    gx=-77d0
    gy=-99d0
    call fill_grid(3,2,x,y,gx,gy)
    write (*,'(3f7.2)') gx
    write (*,'(3f7.2)') gy
    call fill_grid(3,0,x,y,gx,gy)
    write (*,'(3f7.2)') gx
    write (*,'(3f7.2)') gy
end program
