module dot_mod
    implicit none
contains
    function dot_stride(n,x,sx,y,sy) result(z)
        integer :: n,sx,sy,i,ix,iy
        real(8) :: x(*),y(*),z
        z=0d0
        ix=1
        iy=1
        if(sx<0)ix=1-(n-1)*sx
        if(sy<0)iy=1-(n-1)*sy
        do i=1,n
            z=z+x(ix)*y(iy)
            ix=ix+sx
            iy=iy+sy
        end do
    end function
end module
program example
    use dot_mod
    implicit none
    real(8) :: x(4),y(3)
    x=[1d0,2d0,3d0,4d0]
    y=[5d0,6d0,7d0]
    print *,int(dot_stride(2,x,2,y,-1)),int(dot_stride(2,x,1,x,1)),int(dot_stride(0,x,1,y,1))
end program
