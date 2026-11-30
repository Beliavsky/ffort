integer function residue(i,j) result(r)
    implicit none
    integer :: i,j
    if (j==0) then
        write (*,'(a,i4)') 'invalid divisor: ',j
        stop 1
    end if
    r=mod(i,j)
    if (r<0) r=r+abs(j)
end function residue
