program example
    implicit none
    real(8) :: a(2,3)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
    call report(2,3,a,"Full")
    call report_part(2,3,a,2,2,2,3,"Part")
    call report(0,3,a,"Empty")
    if(any(a/=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3]))) stop 1
end program

subroutine report(m,n,a,title)
    implicit none
    integer :: m,n
    real(8) :: a(m,n)
    character(*) :: title
    call report_part(m,n,a,1,1,m,n,title)
end subroutine

subroutine report_part(m,n,a,ilo,jlo,ihi,jhi,title)
    implicit none
    integer :: m,n,ilo,jlo,ihi,jhi,i,j,width
    real(8) :: a(m,n)
    character(*) :: title
    character(14) :: entries(4)
    write (*,'(a)') trim(title)
    if(m==0.or.n==0) return
    width=jhi-jlo+1
    do i=ilo,ihi
        do j=jlo,jhi
            write(entries(j-jlo+1),'(g14.6)') a(i,j)
        end do
        write (*,'(i3,a,4a14)') i,':',entries(1:width)
    end do
end subroutine
