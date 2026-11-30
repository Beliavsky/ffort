module vec_mod
    implicit none
contains
    subroutine add_scaled(n, alpha, x, sx, y, sy)
        integer :: n, sx, sy, i, ix, iy, m
        real(8) :: alpha, x(*), y(*)
        if (n<=0 .or. alpha==0d0) return
        if (sx==1 .and. sy==1) then
            m=mod(n,2)
            y(1:m)=y(1:m)+alpha*x(1:m)
            do i=m+1,n
                y(i)=y(i)+alpha*x(i)
            end do
        else
            ix=1
            iy=1
            if (sx<0) ix=1-(n-1)*sx
            if (sy<0) iy=1-(n-1)*sy
            do i=1,n
                y(iy)=y(iy)+alpha*x(ix)
                ix=ix+sx
                iy=iy+sy
            end do
        end if
    end
end module

program p
    use vec_mod
    implicit none
    real(8) :: a(5), b(6)
    a=[2d0,99d0,3d0,99d0,5d0]
    b=[10d0,-99d0,20d0,-99d0,30d0,-99d0]
    call add_scaled(3,2d0,a,-2,b,2)
    print *,int(a),int(b)
    call add_scaled(3,0d0,a,-2,b,2)
    call add_scaled(0,2d0,a,-2,b,2)
    print *,int(b)
    b=0d0
    call add_scaled(3,2d0,a,1,b,1)
    print *,int(b)
    call add_scaled(2,2d0,a,1,b,1)
    print *,int(b)
end program
