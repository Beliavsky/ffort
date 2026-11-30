module lsq
  implicit none
  integer, private :: ncol
contains
  subroutine startup(n)
    integer, intent(in) :: n
    ncol=n
  end subroutine
  subroutine check()
    integer :: work(ncol)
    work=5
    print *,size(work),sum(work)
  end subroutine
end module
program demo
  use lsq
  implicit none
  call startup(3)
  call check()
  call startup(5)
  call check()
end program
