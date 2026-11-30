program check_spacing
    implicit none
    integer :: inserted(1), used
    real(8) :: old(2), result(3)
    inserted=[1]
    old=[2d0,8d0]
    call fill_spacing(3,inserted,2,old,used,result)
    print *,used,int(result)
end program
subroutine fill_spacing(cap,inserted,n,old,used,result)
    implicit none
    integer :: cap,n,used,i,j
    integer :: inserted(n-1)
    real(8) :: old(n),result(cap)
    used=0
    do i=1,n-1
        do j=0,inserted(i)
            used=used+1
            if(used>cap) error stop 1
            result(used)=old(i)+(old(i+1)-old(i))*j/(inserted(i)+1)
        end do
    end do
    used=used+1
    if(used>cap) error stop 1
    result(used)=old(n)
end subroutine
