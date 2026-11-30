program demo
    implicit none
    real(8), external :: det3
    real(8) :: a(3,3)
    a=reshape([2d0,1d0,0d0,1d0,3d0,2d0,4d0,0d0,1d0],[3,3])
    print *,det3(a), a(2,1),a(3,2)
end program

real(8) function det3(a)
    implicit none
    real(8) :: a(3,3)
    real(8) :: b(2,2),det2
    integer :: i,j,k,shift
    det3=0d0
    do k=1,3
        do j=1,2
            if(j<k)then
                shift=0
            else
                shift=1
            end if
            do i=1,2
                b(i,j)=a(i+1,j+shift)
            end do
        end do
        det3=det3+(-1)**(k+1)*a(1,k)*det2(b)
    end do
end function

real(8) function det2(a)
    implicit none
    real(8) :: a(2,2)
    det2=a(1,1)*a(2,2)-a(2,1)*a(1,2)
end function
