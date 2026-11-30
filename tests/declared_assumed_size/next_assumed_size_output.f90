program witness
    implicit none
    real(8) :: values(2)
    values(1)=1.0d0
    values(2)=7.0d0
    call dump(2,values,'total')
end program
subroutine dump(n,values,title)
    implicit none
    integer :: n
    real(8) :: values(*)
    character(*) :: title
    write (*,'(a,1x,i0)') trim(title), int(sum(values(1:n)))
end subroutine
