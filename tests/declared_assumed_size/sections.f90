program test_sections
    implicit none
    real(8) :: a(7)
    a=[1d0,2d0,3d0,4d0,5d0,6d0,7d0]
    call report(7,a)
end program
subroutine report(n,a)
    implicit none
    integer :: n
    real(kind=8) :: a(*)
    integer :: idx(4)
    idx=[n,2,n,1]
    if(all(a(1:n)==aint(a(1:n)))) then
        write(*,'(4(i0,1x))') int(sum(a(2:n:2))), int(sum(a(n:1:-2))), int(sum(a(2:1))), int(sum(a(idx(:))))
    end if
    write(*,'(i0)') int(sum(a(:n)))
end subroutine
