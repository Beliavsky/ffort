program example
    implicit none
    real(8) :: a(2,3)
    a=reshape([-1d0,2d0,0d0,-3d0,4d0,0d0],[2,3])
    call report(2,3,a,"Signs")
    if(any(a/=reshape([-1d0,2d0,0d0,-3d0,4d0,0d0],[2,3]))) stop 1
end program

subroutine report(m,n,a,title)
    implicit none
    integer :: m,n,i,j,jlo,jhi
    real(8) :: a(m,n)
    character(*) :: title
    character(7) :: row
    character :: symbol_for
    write (*,'(a)') trim(title)
    do jlo=1,n,3
        jhi=min(n,jlo+2)
        write (*,'(10x,3i1)') (mod(j,10),j=jlo,jhi)
        do i=1,m
            do j=jlo,jhi
                row(j+1-jlo:j+1-jlo)=symbol_for(a(i,j))
            end do
            write (*,'(i8,2x,a)') i,row(1:jhi+1-jlo)
        end do
    end do
end subroutine

function symbol_for(x)
    implicit none
    real(8) :: x
    character :: symbol_for
    if (x<0d0) then
        symbol_for='-'
    else if (x==0d0) then
        symbol_for='0'
    else
        symbol_for='+'
    end if
end function
