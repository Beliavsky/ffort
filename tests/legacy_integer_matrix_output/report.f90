program report
    implicit none
    integer :: a(3,2)
    a=reshape([2,4,6,8,10,12],[3,2])
    call report_all(3,2,a,'even integers')
    call report_all(0,2,a,'empty matrix')
    print *,a(3,2)
end program

subroutine report_all(m,n,a,title)
    implicit none
    integer :: m,n
    integer :: a(m,n)
    character(*) :: title
    call report_rows(m,n,a,1,m,title)
end subroutine

subroutine report_rows(m,n,a,first,last,title)
    implicit none
    integer :: m,n
    integer :: a(m,n)
    integer :: first,last
    character(*) :: title
    integer :: i,j
    character(4) :: text(2)
    write(*,'(a)') trim(title)
    do i=first,last
        do j=1,n
            write(text(j),'(i4)') a(i,j)
        end do
        write(*,'(2a4)') (text(j),j=1,n)
    end do
end subroutine
