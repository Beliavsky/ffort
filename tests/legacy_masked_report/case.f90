subroutine report(n,x,m,select_idx,label)
    implicit none
    integer :: n,m
    real(8) :: x(n)
    integer :: select_idx(m),i
    character(*) :: label
    write (*,'(a)') trim(label)
    do i=1,m
        write (*,'(i3,1x,i3,1x,g14.6)') i,select_idx(i),x(select_idx(i))
    end do
end

program verify
    implicit none
    real(8) :: x(5)
    integer :: ids(5)
    x=[8d0,1d0,12d0,5d0,42d0]
    ids=[3,1,3,2,99]
    call report(4,x,3,ids,'show  ')
    call report(4,x,0,ids,'empty')
end program
